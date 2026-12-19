class_name BattleView3D
extends Control

const BASE_VIEW_H := 25.0
const MISSING_LAYER_FILL := Color(0.5, 0.5, 0.5, 1.0)
const DEFAULT_MEADOW_PATH := "res://windows/Battle/scenes/meadow_map.tscn"
const PixelRig := preload("res://windows/Battle/view_3d/pixel_viewport_rig.gd")

@export_group("Grass Carpet")
## 草丛之间的网格间距（米，越小草坪越密）
@export_range(0.08, 0.35, 0.005) var grass_spacing: float = 0.11
## 单簇草片的基础宽和高（米）
@export var grass_blade_size: Vector2 = Vector2(0.48, 0.36)
## 中心角色脚下自然泥土空地的基础半径（米）
@export_range(0.5, 5.0, 0.1) var dirt_clearing_radius: float = 2.0

@export_group("Depth of Field")
## 是否默认开启移轴景深虚化效果
@export var dof_enabled: bool = true
## 远景开始虚化的离焦距离（米，越大清晰区越深）
@export_range(1.0, 15.0, 0.2) var dof_far_start: float = 3.6
## 远景从开始虚化到最大模糊的过渡距离（米）
@export_range(4.0, 25.0, 0.5) var dof_far_range: float = 12.5
## 景深允许的最大模糊半径上限（像素）
@export_range(1.0, 10.0, 0.5) var dof_max_radius: float = 7.0

var _mat_world: ShaderMaterial
var _mat_unit: ShaderMaterial
var _tex_albedo: Texture2DArray
var _tex_height: Texture2DArray

var _rig := PixelRig.new()
var _grass_sys := BattleGrassSystem.new()
var _weather_ctrl := BattleWeatherController.new()
var _hover_outline := MonsterHoverOutline.new()

var _screen_fade: float = 0.0
var _initialized: bool = false
var _stage_root: Node3D
var _stage_scene_path: String = DEFAULT_MEADOW_PATH

@onready var sub_vp: SubViewport = %SubViewport
@onready var world: Node3D = %World
@onready var world_env: WorldEnvironment = %WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SubViewport/World/MorningSunLight
@onready var fill_light: DirectionalLight3D = $SubViewport/World/SkyFillLight
@onready var cam: Camera3D = %Camera3D
@onready var post_rect: TextureRect = %PostProcessRect
@onready var meadow_map: Node3D = %MeadowMap


func initialize() -> void:
	if _initialized:
		return
	_initialized = true
	_init_shared_materials()
	_stage_root = meadow_map
	_apply_world_material(_stage_root)

	_rig.setup(sub_vp, cam, post_rect, true, PixelRig.DEFAULT_CAM_DIST)
	_rig.set_dof_params(dof_enabled, dof_far_start, dof_far_range, dof_max_radius)
	_hover_outline.setup(self, post_rect)

	_grass_sys.setup(world, height_at, grass_spacing, grass_blade_size, dirt_clearing_radius)
	_init_weather_controller()
	_on_view_resized()
	resized.connect(_on_view_resized)
	sync_active(is_visible_in_tree())


func sync_active(active: bool) -> void:
	_rig.set_active(active)
	if not active:
		_hover_outline.clear()


func get_default_view_height() -> float:
	var aspect := maxf(0.5, size.x / maxf(size.y, 1.0))
	return maxf(BASE_VIEW_H, 42.0 / aspect)


func step_visuals(rdt: float, paused: bool) -> void:
	var view_h := get_default_view_height()
	_rig.update_ortho_camera(view_h, Vector3(0.0, 0.25, 0.0))
	if not paused:
		_screen_fade = minf(1.0, _screen_fade + rdt * 1.45)
	_rig.sync_frame_uniforms()
	_hover_outline.sync_sub_texel(_rig.sub_texel)
	_weather_ctrl.update(rdt, paused, _screen_fade)


func get_unit_material() -> ShaderMaterial:
	return _mat_unit


func get_world_root() -> Node3D:
	return world


func get_viewport_size() -> Vector2i:
	return sub_vp.size


func height_at(x: float, z: float) -> float:
	if _stage_root != null and is_instance_valid(_stage_root) and _stage_root.has_method("height_at"):
		return float(_stage_root.call("height_at", x, z))
	return 0.0


func load_stage(preset: MapStagePreset) -> void:
	var target_path := (
			preset.stage_scene_path
			if preset != null
			and not preset.stage_scene_path.is_empty()
			else DEFAULT_MEADOW_PATH
	)
	if target_path != _stage_scene_path:
		_replace_stage(preset, target_path)
	if _mat_world != null:
		var cov := preset.world_cover if preset != null else MapStagePreset.DEFAULT_COVER
		var col := preset.world_cover_color if preset != null else MapStagePreset.DEFAULT_COVER_COLOR
		_mat_world.set_shader_parameter("u_cover", cov)
		_mat_world.set_shader_parameter("u_cover_col", Vector3(col.r, col.g, col.b))
	_configure_grass(preset)


func _replace_stage(preset: MapStagePreset, target_path: String) -> void:
	var next_scene := (
			preset.resolve_stage_scene()
			if preset != null
			and not preset.stage_scene_path.is_empty()
			else (load(target_path) as PackedScene)
	)
	if next_scene != null:
		if _stage_root != null and is_instance_valid(_stage_root):
			world.remove_child(_stage_root)
			_stage_root.queue_free()
		_stage_root = next_scene.instantiate() as Node3D
		_stage_scene_path = target_path
		if _stage_root != null:
			world.add_child(_stage_root)
			_apply_world_material(_stage_root)


func _configure_grass(preset: MapStagePreset) -> void:
	var g_enabled := preset.grass_enabled if preset != null else true
	var g_spacing := preset.grass_spacing if preset != null else grass_spacing
	var g_blade := preset.grass_blade_size if preset != null else grass_blade_size
	var g_dirt := preset.dirt_clearing_radius if preset != null else dirt_clearing_radius
	_grass_sys.configure(g_enabled, g_spacing, g_blade, g_dirt, height_at)


func set_trample_targets(targets: Array[Vector4]) -> void:
	_grass_sys.set_trample_targets(targets)


func is_grass_enabled() -> bool:
	return _grass_sys.is_enabled()


func get_dirt_clearing_radius() -> float:
	return _grass_sys.get_dirt_radius()


func set_weather_visual(preset: WeatherVisualPreset, immediate: bool = false) -> void:
	_weather_ctrl.set_visual_preset(preset, immediate)


func is_weather_transitioning() -> bool:
	return _weather_ctrl.is_transitioning()


func toggle_dof() -> void:
	dof_enabled = _rig.toggle_dof()


func set_post_pixel_enabled(enabled: bool) -> void:
	_rig.set_post_pixel_enabled(enabled)
	_hover_outline.resize(sub_vp.size, _rig.post_pixel_enabled)


func is_post_pixel_enabled() -> bool:
	return _rig.post_pixel_enabled


func world_to_screen(world_pos: Vector3) -> Vector2:
	var sp := cam.unproject_position(world_pos)
	var vp_sz := Vector2(sub_vp.size)
	if vp_sz.x < 1.0 or vp_sz.y < 1.0:
		return Vector2(-9999.0, -9999.0)
	return Vector2(sp.x / vp_sz.x * size.x, sp.y / vp_sz.y * size.y)


func screen_to_ray(local_pos: Vector2) -> Dictionary:
	if cam == null or sub_vp == null or size.x < 1.0 or size.y < 1.0:
		return {}
	var vp_sz := Vector2(sub_vp.size)
	if vp_sz.x < 1.0 or vp_sz.y < 1.0:
		return {}
	var vp_pos := Vector2(local_pos.x / size.x * vp_sz.x, local_pos.y / size.y * vp_sz.y)
	return {
		"origin": cam.project_ray_origin(vp_pos),
		"dir": cam.project_ray_normal(vp_pos),
	}


func set_hovered_enemy(unit: BattleUnit, pos_3d: Vector3) -> void:
	_hover_outline.set_target(unit, pos_3d, cam, is_visible_in_tree())


func clear_hovered_enemy() -> void:
	_hover_outline.clear()


func is_hover_outline_visible() -> bool:
	return _hover_outline.is_visible()


func get_hovered_enemy() -> BattleUnit:
	return _hover_outline.target_unit()


func _on_view_resized() -> void:
	var vp_sz := _rig.resize_to_display(size)
	_hover_outline.resize(vp_sz, _rig.post_pixel_enabled)


func _init_weather_controller() -> void:
	var initial := WeatherCatalog.default_weather().visual_preset
	var scene := BattleWeatherController.SceneBindings.new()
	scene.environment = world_env
	scene.sun = sun_light
	scene.fill = fill_light
	scene.mist = _rig.mist_mat
	scene.post = _rig.post_mat
	scene.ground = _mat_world
	scene.grass = _grass_sys.grass_mat
	_weather_ctrl.init(world, initial, PixelRig.DEFAULT_CAM_DIST, scene)


func _load_layer_img(path: String) -> Image:
	var res := load(path)
	var img: Image = null
	if res is Texture2D:
		img = (res as Texture2D).get_image()
	elif res is Image:
		img = res as Image
	if img == null:
		img = Image.create(64, 64, false, Image.FORMAT_RGBA8)
		img.fill(MISSING_LAYER_FILL)
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	if not img.has_mipmaps():
		img.generate_mipmaps()
	return img


func _init_shared_materials() -> void:
	var layer_names := [
		"00_dirt", "01_rock", "02_mason", "03_wood", "04_cobble",
		"05_metal", "06_slate", "07_cloth", "08_plain", "09_bark", "10_leaf",
	]
	var imgs_a: Array[Image] = []
	var imgs_h: Array[Image] = []
	for nm in layer_names:
		imgs_a.append(_load_layer_img("res://windows/Battle/assets/textures/albedo_%s.png" % nm))
		imgs_h.append(_load_layer_img("res://windows/Battle/assets/textures/height_%s.png" % nm))
	_tex_albedo = Texture2DArray.new()
	_tex_albedo.create_from_images(imgs_a)
	_tex_height = Texture2DArray.new()
	_tex_height.create_from_images(imgs_h)

	_mat_world = ShaderMaterial.new()
	_mat_world.shader = load("res://windows/Battle/shaders/lit_world.gdshader")
	_mat_world.set_shader_parameter("u_tex_a", _tex_albedo)
	_mat_world.set_shader_parameter("u_tex_h", _tex_height)
	_mat_world.set_shader_parameter("u_bump", 0.055)
	_mat_world.set_shader_parameter("u_wind", 1.1)
	_mat_world.set_shader_parameter("u_is_instanced", false)
	_mat_world.set_shader_parameter("u_cover", Vector4(0.42, 0.66, 0.88, 0.60))
	_mat_world.set_shader_parameter("u_cover_col", Vector3(0.24, 0.42, 0.16))
	_mat_world.set_shader_parameter("u_cover_p", Vector4(0.92, 0.35, 0.35, 0.0))

	_mat_unit = ShaderMaterial.new()
	_mat_unit.shader = load("res://windows/Battle/shaders/lit_unit.gdshader")
	_mat_unit.set_shader_parameter("u_tex_a", _tex_albedo)
	_mat_unit.set_shader_parameter("u_anim_lut", UnitAnimConfig.get_default_lut_texture())


func _apply_world_material(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.material_override == null:
			mi.material_override = _mat_world
	for c in n.get_children():
		_apply_world_material(c)
