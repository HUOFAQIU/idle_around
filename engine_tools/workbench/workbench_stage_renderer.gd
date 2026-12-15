class_name WorkbenchStageRenderer
extends RefCounted


const UNIT_SHADER: Shader = preload("res://windows/Battle/shaders/lit_unit.gdshader")
const TEX_ALBEDO_DIRT: Texture2D = preload("res://windows/Battle/assets/textures/albedo_00_dirt.png")
const FALLBACK_DUMMY_MONSTER: MonsterData = preload("res://base_mods/core/monsters/green_slime/green_slime_monster.tres")

var view: BattleView3D
var unit_mmi: MultiMeshInstance3D
var unit_mm: MultiMesh
var unit_mat: ShaderMaterial
var _unit_buf := PackedFloat32Array()
var vessel_mmi: MultiMeshInstance3D
var vessel_mm: MultiMesh
var _vessel_mat: ShaderMaterial
var _vessel_buf := PackedFloat32Array()
var vessel_spin_phase: float = 0.0
var dummy_mmi: MultiMeshInstance3D
var _dummy_mm: MultiMesh
var _dummy_mat: ShaderMaterial
var _dummy_buf := PackedFloat32Array()
var dummy_monster: MonsterData = FALLBACK_DUMMY_MONSTER
var dummy_flash: float = 0.0
var dummy_dead_timer: float = 0.0
var dummy_respawn_pop: float = 1.0
var dummy_pos := Vector3(2.8, 0.0, 0.0)
var player_profile: PlayerProfile
var attached_vessel: SoulVesselData
var player_cast_pulse: float = 0.0
var show_dummy: bool = true
var yaw_degrees: float = 0.0
var phase: float = 0.0
var swing: float = 0.0
var flash: float = 0.0
var preview_visible: bool = true
var dead_timer: float = 0.0
var respawn_pop: float = 1.0
var monster: MonsterData


func setup_unit_meshes() -> void:
	var world := view.get_world_root()
	var default_lut := UnitAnimConfig.get_default_lut_texture()
	var tex_arr := Texture2DArray.new()
	var img := TEX_ALBEDO_DIRT.get_image()
	if img != null:
		tex_arr.create_from_images([img])
	unit_mat = _make_unit_material(tex_arr, default_lut)

	unit_mm = MultiMesh.new()
	unit_mm.transform_format = MultiMesh.TRANSFORM_3D
	unit_mm.use_colors = true
	unit_mm.use_custom_data = true
	unit_mm.instance_count = 1
	unit_mm.visible_instance_count = 1
	_unit_buf.resize(20)

	unit_mmi = MultiMeshInstance3D.new()
	unit_mmi.name = "WorkbenchUnitPreview"
	unit_mmi.multimesh = unit_mm
	unit_mmi.material_override = unit_mat
	unit_mmi.extra_cull_margin = 16384.0
	world.add_child(unit_mmi)

	_vessel_mat = _make_unit_material(tex_arr, default_lut)

	vessel_mm = MultiMesh.new()
	vessel_mm.transform_format = MultiMesh.TRANSFORM_3D
	vessel_mm.use_colors = true
	vessel_mm.use_custom_data = true
	vessel_mm.instance_count = 1
	vessel_mm.visible_instance_count = 0
	_vessel_buf.resize(20)

	vessel_mmi = MultiMeshInstance3D.new()
	vessel_mmi.name = "WorkbenchAttachedVessel"
	vessel_mmi.multimesh = vessel_mm
	vessel_mmi.material_override = _vessel_mat
	vessel_mmi.visible = false
	vessel_mmi.extra_cull_margin = 16384.0
	world.add_child(vessel_mmi)

	_setup_dummy_mesh(world, tex_arr, default_lut)


func _make_unit_material(tex_arr: Texture2DArray, default_lut: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = UNIT_SHADER
	if tex_arr.get_layers() > 0:
		mat.set_shader_parameter("u_tex_a", tex_arr)
	mat.set_shader_parameter("u_anim_lut", default_lut)
	return mat


func _setup_dummy_mesh(
		world: Node3D,
		tex_arr: Texture2DArray,
		default_lut: Texture2D
) -> void:
	_dummy_mat = _make_unit_material(tex_arr, default_lut)
	_dummy_mm = MultiMesh.new()
	_dummy_mm.transform_format = MultiMesh.TRANSFORM_3D
	_dummy_mm.use_colors = true
	_dummy_mm.use_custom_data = true
	_dummy_mm.instance_count = 1
	_dummy_mm.visible_instance_count = 1
	_dummy_buf.resize(20)

	dummy_mmi = MultiMeshInstance3D.new()
	dummy_mmi.name = "WorkbenchTargetDummy"
	dummy_mmi.multimesh = _dummy_mm
	dummy_mmi.material_override = _dummy_mat
	dummy_mmi.extra_cull_margin = 16384.0
	world.add_child(dummy_mmi)
	set_dummy_monster(FALLBACK_DUMMY_MONSTER)


func set_dummy_monster(m: MonsterData) -> void:
	dummy_monster = m if m != null else FALLBACK_DUMMY_MONSTER
	dummy_flash = 0.0
	dummy_dead_timer = 0.0
	dummy_respawn_pop = 1.0
	if _dummy_mm == null or dummy_mmi == null:
		return
	var mesh := dummy_monster.resolve_mesh_3d() if dummy_monster != null else null
	_dummy_mm.mesh = mesh
	if mesh != null:
		_apply_mesh_material(_dummy_mat, mesh)
	_apply_dummy_anim_config()
	dummy_mmi.visible = preview_visible and show_dummy and mesh != null


func _apply_dummy_anim_config() -> void:
	if _dummy_mat == null:
		return
	var cfg := dummy_monster.anim_config if dummy_monster != null else null
	if cfg == null:
		cfg = UnitAnimConfig.new()
	cfg.apply_to_material(_dummy_mat)


func dummy_visual_scale() -> float:
	if dummy_monster != null:
		return dummy_monster.visual_scale
	return 0.95


func dummy_hit_height() -> float:
	if dummy_monster != null:
		return dummy_monster.hit_height
	return 0.65


func dummy_body_radius_3d() -> float:
	var raw_r := dummy_monster.body_radius if dummy_monster != null else 6.0
	return raw_r * BattleWorldPresenter.LOGIC_TO_3D_SCALE


func dummy_debris_color() -> Color:
	if dummy_monster != null:
		return dummy_monster.debris_color
	return Color(0.55, 0.85, 1.0, 1.0)


func sync_attached_vessel_mesh() -> void:
	if vessel_mm == null or vessel_mmi == null:
		return
	var mesh: Mesh = (
			attached_vessel.resolve_mesh_3d()
			if (uses_player_mesh() and attached_vessel != null)
			else null
	)
	if mesh != null:
		if vessel_mm.mesh != mesh:
			vessel_mm.mesh = mesh
		vessel_mm.visible_instance_count = 1
		_apply_mesh_material(_vessel_mat, mesh)
		vessel_mmi.visible = preview_visible
	else:
		vessel_mm.visible_instance_count = 0
		vessel_mmi.visible = false


func _apply_mesh_material(mat: ShaderMaterial, mesh: Mesh) -> void:
	if mat == null or mesh == null:
		return
	var surface_mat := (
			mesh.surface_get_material(0) as StandardMaterial3D
			if mesh.get_surface_count() > 0
			else null
	)
	var albedo_tex: Texture2D = surface_mat.albedo_texture if surface_mat != null else null
	mat.set_shader_parameter("u_use_albedo_tex", albedo_tex != null)
	if albedo_tex != null:
		mat.set_shader_parameter("u_albedo_tex", albedo_tex)


func apply_subject_mesh(mesh: Mesh) -> void:
	if unit_mm == null:
		return
	unit_mm.mesh = mesh
	unit_mmi.visible = preview_visible and mesh != null
	if mesh != null:
		_apply_mesh_material(unit_mat, mesh)


func uses_player_mesh() -> bool:
	return player_profile != null and monster == null


func current_cast_origin(origin3: Vector3) -> Vector3:
	return origin3 + Vector3(0.0, maxf(current_hit_height(), 0.9), 0.0)


func current_visual_scale() -> float:
	if monster != null:
		return monster.visual_scale
	if player_profile != null:
		return player_profile.visual_scale
	return 1.0


func current_hit_height() -> float:
	if monster != null:
		return monster.hit_height
	return 0.85


func current_body_radius_3d() -> float:
	if monster != null:
		return monster.body_radius * BattleWorldPresenter.LOGIC_TO_3D_SCALE
	return 6.0 * BattleWorldPresenter.LOGIC_TO_3D_SCALE


func push_unit_buffers(mv: float) -> void:
	if unit_mm == null or unit_mm.mesh == null:
		return
	var pop_ease := 1.0 - pow(1.0 - clampf(respawn_pop, 0.0, 1.0), 3.0)
	var sc := current_visual_scale() * pop_ease
	var yaw := deg_to_rad(yaw_degrees)
	var cy := cos(yaw) * sc
	var sy := sin(yaw) * sc
	var eff_mv := (
			(2.0 + player_cast_pulse * 0.58)
			if (uses_player_mesh() and player_cast_pulse > 0.005)
			else mv
	)
	var py := view.height_at(0.0, 0.0)
	_unit_buf[0] = cy
	_unit_buf[1] = 0.0
	_unit_buf[2] = sy
	_unit_buf[3] = 0.0
	_unit_buf[4] = 0.0
	_unit_buf[5] = sc
	_unit_buf[6] = 0.0
	_unit_buf[7] = py
	_unit_buf[8] = -sy
	_unit_buf[9] = 0.0
	_unit_buf[10] = cy
	_unit_buf[11] = 0.0
	_unit_buf[12] = Color.WHITE.r
	_unit_buf[13] = Color.WHITE.g
	_unit_buf[14] = Color.WHITE.b
	_unit_buf[15] = Color.WHITE.a
	_unit_buf[16] = phase
	_unit_buf[17] = swing
	_unit_buf[18] = flash
	_unit_buf[19] = eff_mv
	unit_mm.buffer = _unit_buf


func push_attached_vessel_buffer() -> void:
	if (
			vessel_mmi == null
			or vessel_mm == null
			or vessel_mm.mesh == null
			or not vessel_mmi.visible
			or attached_vessel == null
	):
		return
	var p_sc := player_profile.visual_scale if player_profile != null else 1.0
	var hover_y := BattleWorldPresenter.VESSEL_HOVER_HEIGHT * p_sc
	var orbit_r := BattleWorldPresenter.VESSEL_ORBIT_RADIUS * p_sc
	var world_ang := deg_to_rad(yaw_degrees) + PI - 1.18
	var vx := sin(world_ang) * orbit_r
	var vz := cos(world_ang) * orbit_r
	var vy := view.height_at(0.0, 0.0) + hover_y
	var v_yaw := fposmod(deg_to_rad(yaw_degrees) + vessel_spin_phase, TAU)
	var sc := clampf(attached_vessel.visual_scale, 0.2, 3.0) * p_sc
	var cy := cos(v_yaw) * sc
	var sy := sin(v_yaw) * sc
	_vessel_buf[0] = cy
	_vessel_buf[1] = 0.0
	_vessel_buf[2] = sy
	_vessel_buf[3] = vx
	_vessel_buf[4] = 0.0
	_vessel_buf[5] = sc
	_vessel_buf[6] = 0.0
	_vessel_buf[7] = vy
	_vessel_buf[8] = -sy
	_vessel_buf[9] = 0.0
	_vessel_buf[10] = cy
	_vessel_buf[11] = vz
	_vessel_buf[12] = Color.WHITE.r
	_vessel_buf[13] = Color.WHITE.g
	_vessel_buf[14] = Color.WHITE.b
	_vessel_buf[15] = Color.WHITE.a
	_vessel_buf[16] = phase
	_vessel_buf[17] = 0.0
	_vessel_buf[18] = 0.0
	_vessel_buf[19] = 0.0
	vessel_mm.buffer = _vessel_buf


func push_dummy_buffer() -> void:
	if _dummy_mm == null or _dummy_mm.mesh == null or not show_dummy:
		return
	var body_r := current_body_radius_3d()
	var dummy_r := dummy_body_radius_3d()
	var near1_r := NineRings.ring_visual_outer_radius(1) * BattleWorldPresenter.LOGIC_TO_3D_SCALE
	var dist := maxf(near1_r - dummy_r, body_r + dummy_r + 0.2)
	var dummy_ang := -PixelViewportRig.CAM_YAW
	var dx := sin(dummy_ang) * dist
	var dz := cos(dummy_ang) * dist
	var dy := view.height_at(dx, dz)
	dummy_pos = Vector3(dx, dy, dz)
	var pop_ease := 1.0 - pow(1.0 - clampf(dummy_respawn_pop, 0.0, 1.0), 3.0)
	var sc := dummy_visual_scale() * pop_ease
	var f_yaw := dummy_ang + PI
	var cy := cos(f_yaw) * sc
	var sy := sin(f_yaw) * sc
	_dummy_buf[0] = cy
	_dummy_buf[1] = 0.0
	_dummy_buf[2] = sy
	_dummy_buf[3] = dx
	_dummy_buf[4] = 0.0
	_dummy_buf[5] = sc
	_dummy_buf[6] = 0.0
	_dummy_buf[7] = dy
	_dummy_buf[8] = -sy
	_dummy_buf[9] = 0.0
	_dummy_buf[10] = cy
	_dummy_buf[11] = dz
	_dummy_buf[12] = Color.WHITE.r
	_dummy_buf[13] = Color.WHITE.g
	_dummy_buf[14] = Color.WHITE.b
	_dummy_buf[15] = Color.WHITE.a
	_dummy_buf[16] = phase * 0.6
	_dummy_buf[17] = 0.0
	_dummy_buf[18] = dummy_flash
	_dummy_buf[19] = 0.0
	_dummy_mm.buffer = _dummy_buf


func refresh_dummy_visibility() -> void:
	if dummy_mmi == null:
		return
	dummy_mmi.visible = (
			preview_visible
			and show_dummy
			and dummy_dead_timer <= 0.0
			and (_dummy_mm != null and _dummy_mm.mesh != null)
	)


func refresh_subject_visibility(visible_on: bool) -> void:
	if unit_mmi != null:
		unit_mmi.visible = (
				visible_on
				and dead_timer <= 0.0
				and (unit_mm != null and unit_mm.mesh != null)
		)
	if vessel_mmi != null:
		vessel_mmi.visible = (
				visible_on
				and dead_timer <= 0.0
				and (vessel_mm != null and vessel_mm.visible_instance_count > 0)
		)


func mesh_top_height() -> float:
	var mesh: Mesh = (
			monster.resolve_mesh_3d()
			if monster != null
			else (player_profile.resolve_mesh_3d() if player_profile != null else null)
	)
	if mesh == null:
		return 0.0
	return maxf(0.0, mesh.get_aabb().end.y) * current_visual_scale()
