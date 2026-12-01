@tool
class_name UnitAnimPreview
extends Node3D

enum PreviewMode {
	IDLE,
	MOVE,
	ATTACK_LOOP,
	MANUAL_ATTACK,
}

const UNIT_SHADER: Shader = preload("res://windows/Battle/shaders/lit_unit.gdshader")
const POST_SHADER: Shader = preload("res://windows/Battle/shaders/post_process.gdshader")
const TEX_ALBEDO_DIRT: Texture2D = preload("res://windows/Battle/assets/textures/albedo_00_dirt.png")
const DEFAULT_MONSTER: MonsterData = preload("res://base_mods/core/monsters/fu/fu_monster.tres")
const FALLBACK_GROUND_COLOR := Color(0.28, 0.42, 0.20, 1.0)
const WHITE_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const BATTLE_CAM_YAW := PI * 0.25
const BATTLE_CAM_ELEV := deg_to_rad(38.0)
const BATTLE_CAM_DIST := 60.0

@export_group("预览目标")
## 拖入任意 PlayerProfile（如小修女 / 小煤灯，优先于 monster_data）
@export var player_profile: PlayerProfile:
	set(value):
		player_profile = value
		_rebuild_unit()
## 拖入任意 MonsterData（自动读取 mesh_3d、visual_scale 与 anim_config）
@export var monster_data: MonsterData = DEFAULT_MONSTER:
	set(value):
		monster_data = value
		_rebuild_unit()
## 手动覆盖网格（不填时优先使用 player_profile 或 monster_data 的 mesh_3d）
@export var override_mesh: Mesh:
	set(value):
		override_mesh = value
		_rebuild_unit()
## 手动覆盖动画配置（不填时优先使用 monster_data.anim_config）
@export var override_anim: UnitAnimConfig:
	set(value):
		override_anim = value
		_apply_anim_params()
## 预览缩放倍率（0 表示自动取 player_profile 或 monster_data 的 visual_scale）
@export_range(0.0, 4.0, 0.05) var override_scale: float = 0.0

@export_group("动画控制")
## 预览动画状态：待机 / 移动 / 循环攻击 / 手动拉进度
@export var preview_mode: PreviewMode = PreviewMode.IDLE
## 移动模拟速度（用于驱动移动相位推进）
@export_range(0.5, 8.0, 0.1) var preview_move_speed: float = 2.6
## 手动攻击进度（仅 MANUAL_ATTACK 模式生效，0=起手，0.52=命中，1=收招）
@export_range(0.0, 1.0, 0.01) var manual_attack_u: float = 0.52
## 模拟周期受击闪白
@export var test_hit_flash: bool = false
## 旋转展示角度（度）
@export_range(-180.0, 180.0, 1.0) var yaw_degrees: float = 0.0

@export_group("像素化实机预览（F6 运行生效）")
## 开启后使用战场同款 38° 等距正交相机 + 像素化后处理渲染
@export var pixel_preview_enabled: bool = true:
	set(value):
		pixel_preview_enabled = value
		_sync_pixel_preview_state()
## 正交视野高度（米）：约 5=特写，10=中景，25=真实战场远景比例
@export_range(2.5, 30.0, 0.5) var pixel_ortho_size: float = 8.0:
	set(value):
		pixel_ortho_size = clampf(value, 2.5, 30.0)
		_update_pixel_camera()
## 像素颗粒倍率（越大像素越粗，战场默认约 2.0~3.0）
@export_range(1.0, 6.0, 0.25) var pixel_texel_scale: float = 2.5:
	set(value):
		pixel_texel_scale = clampf(value, 1.0, 6.0)
		_resize_pixel_viewport()

var _mmi: MultiMeshInstance3D
var _mm: MultiMesh
var _mat: ShaderMaterial
var _buf := PackedFloat32Array()
var _phase: float = 0.0
var _swing: float = 0.0
var _atk_wait: float = 0.0
var _flash: float = 0.0
var _flash_cd: float = 0.0

var _pixel_layer: CanvasLayer
var _pixel_vp: SubViewport
var _pixel_cam: Camera3D
var _pixel_rect: TextureRect
var _pixel_post_mat: ShaderMaterial
var _hud_label: Label
var _dragging: bool = false


func _ready() -> void:
	_setup_stage()
	_rebuild_unit()
	if not Engine.is_editor_hint():
		_setup_pixel_preview()
		get_viewport().size_changed.connect(_resize_pixel_viewport)


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			pixel_ortho_size = clampf(pixel_ortho_size * 0.88, 2.5, 30.0)
			_update_hud_text()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			pixel_ortho_size = clampf(pixel_ortho_size * 1.14, 2.5, 30.0)
			_update_hud_text()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		yaw_degrees = wrapf(yaw_degrees + mm.relative.x * 0.65, -180.0, 180.0)
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed or ke.echo:
			return
		match ke.keycode:
			KEY_P:
				pixel_preview_enabled = not pixel_preview_enabled
			KEY_SPACE:
				preview_mode = ((int(preview_mode) + 1) % 3) as PreviewMode
				_update_hud_text()
			KEY_1:
				pixel_ortho_size = 5.0
				_update_hud_text()
			KEY_2:
				pixel_ortho_size = 10.0
				_update_hud_text()
			KEY_3:
				pixel_ortho_size = 25.0
				_update_hud_text()


func _process(delta: float) -> void:
	if _mm == null or _mat == null:
		return
	var dt := minf(delta, 0.05)
	var cfg := _active_anim_config()
	cfg.apply_to_material(_mat)

	var mv := 0.0
	match preview_mode:
		PreviewMode.IDLE:
			_phase += dt * 2.0
			_swing = 0.0
		PreviewMode.MOVE:
			_phase += dt * preview_move_speed * cfg.move_phase_scale
			_swing = 0.0
			mv = 1.0
		PreviewMode.ATTACK_LOOP:
			_phase += dt * 2.2
			if _swing > 0.0:
				_swing = maxf(0.0, _swing - dt * cfg.attack_speed)
			else:
				_atk_wait -= dt
				if _atk_wait <= 0.0:
					_swing = 1.0
					_atk_wait = 0.45
		PreviewMode.MANUAL_ATTACK:
			_swing = clampf(1.0 - manual_attack_u, 0.0, 1.0)

	if test_hit_flash:
		_flash_cd -= dt
		if _flash_cd <= 0.0:
			_flash = 0.9
			_flash_cd = 0.85
		_flash = maxf(0.0, _flash - dt * cfg.flash_decay)
	else:
		_flash = 0.0

	_push_preview_instance(mv)


func _setup_stage() -> void:
	if get_node_or_null("PreviewGround") == null:
		var ground := MeshInstance3D.new()
		ground.name = "PreviewGround"
		var pm := PlaneMesh.new()
		pm.size = Vector2(24.0, 24.0)
		ground.mesh = pm
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = FALLBACK_GROUND_COLOR
		gmat.roughness = 0.92
		ground.material_override = gmat
		add_child(ground)

	if _mmi == null:
		_mmi = get_node_or_null("PreviewUnit") as MultiMeshInstance3D
	if _mmi == null:
		_mmi = MultiMeshInstance3D.new()
		_mmi.name = "PreviewUnit"
		add_child(_mmi)

	_mat = ShaderMaterial.new()
	_mat.shader = UNIT_SHADER
	var tex_arr := Texture2DArray.new()
	var img := TEX_ALBEDO_DIRT.get_image()
	if img != null:
		tex_arr.create_from_images([img])
		_mat.set_shader_parameter("u_tex_a", tex_arr)
	_mmi.material_override = _mat
	_buf.resize(20)


func _setup_pixel_preview() -> void:
	_pixel_layer = CanvasLayer.new()
	_pixel_layer.name = "PixelPreviewLayer"
	_pixel_layer.layer = 10
	add_child(_pixel_layer)

	_pixel_vp = SubViewport.new()
	_pixel_vp.name = "PixelSubViewport"
	_pixel_vp.world_3d = get_viewport().world_3d
	_pixel_vp.use_hdr_2d = true
	_pixel_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_pixel_vp.msaa_3d = Viewport.MSAA_DISABLED
	_pixel_layer.add_child(_pixel_vp)

	_pixel_cam = Camera3D.new()
	_pixel_cam.name = "PixelOrthoCamera"
	_pixel_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_pixel_cam.near = 0.5
	_pixel_cam.far = 200.0
	_pixel_cam.current = true
	_pixel_vp.add_child(_pixel_cam)

	_pixel_post_mat = ShaderMaterial.new()
	_pixel_post_mat.shader = POST_SHADER
	_pixel_post_mat.set_shader_parameter("u_grade", Vector4(0.96, 0.90, 0.34, 1.0))
	_pixel_post_mat.set_shader_parameter("u_lift", Vector3(0.022, 0.024, 0.018))

	_pixel_rect = TextureRect.new()
	_pixel_rect.name = "PixelPostRect"
	_pixel_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pixel_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pixel_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_pixel_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_pixel_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pixel_rect.texture = _pixel_vp.get_texture()
	_pixel_rect.material = _pixel_post_mat
	_pixel_layer.add_child(_pixel_rect)

	_hud_label = Label.new()
	_hud_label.name = "PreviewHintLabel"
	_hud_label.position = Vector2(14.0, 12.0)
	_hud_label.add_theme_font_size_override("font_size", 14)
	_hud_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.92))
	_hud_label.add_theme_color_override("font_outline_color", Color(0.05, 0.07, 0.10, 0.85))
	_hud_label.add_theme_constant_override("outline_size", 3)
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pixel_layer.add_child(_hud_label)

	_resize_pixel_viewport()
	_update_pixel_camera()
	_sync_pixel_preview_state()


func _sync_pixel_preview_state() -> void:
	if _pixel_rect == null or _pixel_vp == null:
		return
	_pixel_rect.visible = pixel_preview_enabled
	_pixel_vp.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if pixel_preview_enabled else SubViewport.UPDATE_DISABLED
	)
	_update_hud_text()


func _resize_pixel_viewport() -> void:
	if _pixel_vp == null or _pixel_post_mat == null:
		return
	var win_sz := Vector2(get_viewport().get_visible_rect().size)
	var dw := maxf(win_sz.x, 320.0)
	var dh := maxf(win_sz.y, 240.0)
	var ih := maxi(int(roundf(dh / pixel_texel_scale)), 160)
	var iw := maxi(int(roundf(float(ih) * (dw / dh))), 240)
	_pixel_vp.size = Vector2i(iw, ih)
	_pixel_post_mat.set_shader_parameter("u_tex_size", Vector2(iw, ih))
	_pixel_post_mat.set_shader_parameter("u_out_size", Vector2(dw, dh))


func _update_pixel_camera() -> void:
	if _pixel_cam == null:
		return
	var sy := sin(BATTLE_CAM_YAW)
	var cy := cos(BATTLE_CAM_YAW)
	var c_dir := Vector3(cos(BATTLE_CAM_ELEV) * sy, sin(BATTLE_CAM_ELEV), cos(BATTLE_CAM_ELEV) * cy)
	var target := Vector3(0.0, 0.75, 0.0)
	_pixel_cam.size = pixel_ortho_size
	_pixel_cam.look_at_from_position(target + c_dir * BATTLE_CAM_DIST, target, Vector3.UP)


func _update_hud_text() -> void:
	if _hud_label == null:
		return
	var mode_str := "像素实机" if pixel_preview_enabled else "高清原模"
	var anim_str: String = PreviewMode.keys()[int(preview_mode)]
	_hud_label.text = "[%s | %s | 视野 %.1fm]  左键拖动旋转 · 滚轮缩放 · P 切换像素/高清 · Space 切换动作 · 1特写 / 2中景 / 3战场比例" % [
		mode_str, anim_str, pixel_ortho_size
	]


func _resolve_mesh() -> Mesh:
	if override_mesh != null:
		return override_mesh
	if player_profile != null and player_profile.mesh_3d != null:
		return player_profile.mesh_3d
	if monster_data != null:
		return monster_data.mesh_3d
	return null


func _resolve_scale() -> float:
	if override_scale > 0.0:
		return override_scale
	if player_profile != null:
		return player_profile.visual_scale
	if monster_data != null:
		return monster_data.visual_scale
	return 1.0


func _rebuild_unit() -> void:
	if _mmi == null:
		return
	var mesh := _resolve_mesh()
	if mesh == null:
		_mmi.multimesh = null
		_mm = null
		return
	var surface_mat := mesh.surface_get_material(0) as StandardMaterial3D if mesh.get_surface_count() > 0 else null
	var albedo_tex: Texture2D = surface_mat.albedo_texture if surface_mat != null else null
	if _mat != null:
		_mat.set_shader_parameter("u_use_albedo_tex", albedo_tex != null)
		if albedo_tex != null:
			_mat.set_shader_parameter("u_albedo_tex", albedo_tex)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = mesh
	_mm.instance_count = 1
	_mm.visible_instance_count = 1
	_mmi.multimesh = _mm
	_apply_anim_params()
	_push_preview_instance(0.0)


func _apply_anim_params() -> void:
	if _mat == null:
		return
	_active_anim_config().apply_to_material(_mat)


func _active_anim_config() -> UnitAnimConfig:
	if override_anim != null:
		return override_anim
	if player_profile == null and monster_data != null and monster_data.anim_config != null:
		return monster_data.anim_config
	return UnitAnimConfig.new()


func _push_preview_instance(mv: float) -> void:
	if _mm == null:
		return
	var sc := _resolve_scale()
	var yaw := deg_to_rad(yaw_degrees)
	var cy := cos(yaw) * sc
	var sy := sin(yaw) * sc
	_buf[0] = cy; _buf[1] = 0.0; _buf[2] = sy; _buf[3] = 0.0
	_buf[4] = 0.0; _buf[5] = sc; _buf[6] = 0.0; _buf[7] = 0.0
	_buf[8] = -sy; _buf[9] = 0.0; _buf[10] = cy; _buf[11] = 0.0
	_buf[12] = WHITE_COLOR.r; _buf[13] = WHITE_COLOR.g; _buf[14] = WHITE_COLOR.b; _buf[15] = WHITE_COLOR.a
	_buf[16] = _phase
	_buf[17] = _swing
	_buf[18] = _flash
	_buf[19] = mv
	_mm.buffer = _buf
