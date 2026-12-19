class_name MonsterHoverOutline
extends RefCounted

const SILHOUETTE_SHADER_PATH := "res://windows/Battle/shaders/unit_silhouette.gdshader"
const OUTLINE_SHADER_PATH := "res://windows/Battle/shaders/hover_outline.gdshader"
const DEFAULT_OUTLINE_COLOR := Color(1.0, 0.96, 0.78, 0.95)

var _vp: SubViewport
var _cam: Camera3D
var _mesh_inst: MeshInstance3D
var _sil_mat: ShaderMaterial
var _rect: TextureRect
var _outline_mat: ShaderMaterial
var _target_unit: BattleUnit
var _applied_anim_config: UnitAnimConfig
var _using_default_anim: bool = false


func setup(parent: Control, after_node: Node = null) -> void:
	if parent == null or _vp != null:
		return
	_vp = SubViewport.new()
	_vp.name = "HoverOutlineViewport"
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.use_hdr_2d = false
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(_vp)

	_cam = Camera3D.new()
	_cam.name = "HoverOutlineCamera"
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.current = true
	_vp.add_child(_cam)

	_sil_mat = ShaderMaterial.new()
	_sil_mat.shader = load(SILHOUETTE_SHADER_PATH) as Shader
	_apply_default_anim_uniforms()

	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.name = "HoverOutlineProxy"
	_mesh_inst.material_override = _sil_mat
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_inst.extra_cull_margin = 16384.0
	_mesh_inst.visible = false
	_vp.add_child(_mesh_inst)

	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = load(OUTLINE_SHADER_PATH) as Shader
	_outline_mat.set_shader_parameter("u_outline_color", DEFAULT_OUTLINE_COLOR)

	_rect = TextureRect.new()
	_rect.name = "HoverOutlineRect"
	_rect.texture = _vp.get_texture()
	_rect.material = _outline_mat
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.visible = false
	parent.add_child(_rect)
	if after_node != null and after_node.get_parent() == parent:
		parent.move_child(_rect, after_node.get_index() + 1)


func resize(vp_size: Vector2i, post_pixel_enabled: bool) -> void:
	if _vp == null or _outline_mat == null:
		return
	var sz := Vector2i(maxi(vp_size.x, 2), maxi(vp_size.y, 2))
	_vp.size = sz
	_outline_mat.set_shader_parameter("u_tex_size", Vector2(sz))
	_outline_mat.set_shader_parameter("u_post_pixel", post_pixel_enabled)


func sync_sub_texel(sub_texel: Vector2) -> void:
	if _outline_mat != null:
		_outline_mat.set_shader_parameter("u_sub", sub_texel)


func set_target(
		unit: BattleUnit,
		pos_3d: Vector3,
		main_cam: Camera3D,
		active: bool
) -> void:
	if (
			not active
			or _vp == null
			or main_cam == null
			or unit == null
			or not is_instance_valid(unit)
			or unit.is_dead
			or unit.monster_data == null
	):
		clear()
		return
	var mesh := unit.monster_data.resolve_mesh_3d()
	if mesh == null:
		clear()
		return

	_target_unit = unit
	_sync_camera(main_cam)
	_sync_mesh(unit, mesh, pos_3d)
	_sync_anim_uniforms(unit)
	_mesh_inst.visible = true
	_rect.visible = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func clear() -> void:
	_target_unit = null
	if _mesh_inst != null:
		_mesh_inst.visible = false
	if _rect != null:
		_rect.visible = false
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func is_visible() -> bool:
	return _rect != null and _rect.visible


func target_unit() -> BattleUnit:
	if _target_unit != null and is_instance_valid(_target_unit) and not _target_unit.is_dead:
		return _target_unit
	return null


func _sync_camera(main_cam: Camera3D) -> void:
	_cam.projection = main_cam.projection
	_cam.size = main_cam.size
	_cam.near = main_cam.near
	_cam.far = main_cam.far
	_cam.global_transform = main_cam.global_transform


func _sync_mesh(unit: BattleUnit, mesh: Mesh, pos_3d: Vector3) -> void:
	if _mesh_inst.mesh != mesh:
		_mesh_inst.mesh = mesh
	var sc := unit.visual_scale
	var cy := cos(unit.yaw) * sc
	var sy := sin(unit.yaw) * sc
	var basis := Basis(
			Vector3(cy, 0.0, -sy),
			Vector3(0.0, sc, 0.0),
			Vector3(sy, 0.0, cy)
	)
	_mesh_inst.transform = Transform3D(basis, pos_3d)


func _sync_anim_uniforms(unit: BattleUnit) -> void:
	var cfg := unit.monster_data.anim_config
	if cfg != null:
		if _applied_anim_config != cfg or _using_default_anim:
			_applied_anim_config = cfg
			_using_default_anim = false
			var windup := clampf(cfg.attack_windup, 0.05, 0.8)
			var strike := clampf(cfg.attack_strike, windup + 0.05, 0.98)
			_sil_mat.set_shader_parameter(
					"u_anim_move", Vector3(cfg.move_amp, cfg.move_freq, cfg.idle_sway)
			)
			_sil_mat.set_shader_parameter(
					"u_anim_atk", Vector3(windup, strike, cfg.attack_lunge)
			)
			_sil_mat.set_shader_parameter("u_anim_lut", cfg.get_lut_texture())
	elif not _using_default_anim:
		_apply_default_anim_uniforms()
	_sil_mat.set_shader_parameter(
			"u_custom", Vector4(unit.anim_phase, unit.swing, unit.flash, unit.move_blend)
	)


func _apply_default_anim_uniforms() -> void:
	_applied_anim_config = null
	_using_default_anim = true
	_sil_mat.set_shader_parameter("u_anim_move", Vector3(1.0, 1.0, 1.0))
	_sil_mat.set_shader_parameter("u_anim_atk", Vector3(0.40, 0.65, 1.0))
	_sil_mat.set_shader_parameter("u_anim_lut", UnitAnimConfig.get_default_lut_texture())
