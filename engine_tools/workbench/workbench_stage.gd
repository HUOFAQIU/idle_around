class_name WorkbenchStage
extends RefCounted

enum AnimMode {
	IDLE,
	MOVE,
	ATTACK_LOOP,
	SINGLE_ATTACK,
	MANUAL_ATTACK,
}

const ARENA_SCENE: PackedScene = preload("res://windows/Battle/scenes/battle_arena.tscn")
const UNIT_SHADER: Shader = preload("res://windows/Battle/shaders/lit_unit.gdshader")
const TEX_ALBEDO_DIRT: Texture2D = preload("res://windows/Battle/assets/textures/albedo_00_dirt.png")
const FALLBACK_DUMMY_MONSTER: MonsterData = preload("res://base_mods/core/monsters/green_slime/green_slime_monster.tres")
const LOOT_NORMAL := Color(0.55, 2.15, 1.95, 0.92)
const LOOT_BOSS := Color(2.20, 0.95, 2.60, 0.96)
const DEATH_RESPAWN_DELAY: float = 1.1

var _view: BattleView3D
var _fx := BattleFxPool.new()
var _sfx := BattleSfxPool.new()

var _unit_mmi: MultiMeshInstance3D
var _unit_mm: MultiMesh
var _unit_mat: ShaderMaterial
var _unit_buf := PackedFloat32Array()

var _vessel_mmi: MultiMeshInstance3D
var _vessel_mm: MultiMesh
var _vessel_mat: ShaderMaterial
var _vessel_buf := PackedFloat32Array()
var _vessel_spin_phase: float = 0.0

var _dummy_mmi: MultiMeshInstance3D
var _dummy_mm: MultiMesh
var _dummy_buf := PackedFloat32Array()
var _dummy_flash: float = 0.0
var _dummy_pos := Vector3(2.8, 0.0, 0.0)

var _guide_mi: MeshInstance3D
var _guide_mesh: ImmediateMesh
var _guide_mat: StandardMaterial3D
var _nine_rings_overlay: Control
var _show_nine_rings: bool = false

var _monster: MonsterData
var _player_profile: PlayerProfile
var _attached_vessel: SoulVesselData
var _player_cast_pulse: float = 0.0
var _fallback_anim := UnitAnimConfig.new()
var _anim_mode: AnimMode = AnimMode.IDLE
var _time_scale: float = 1.0
var _show_guides: bool = false
var _show_dummy: bool = true
var _grass_on: bool = true
var _post_pixel_on: bool = true
var _yaw_degrees: float = 0.0
var _view_h: float = BattleView3D.BASE_VIEW_H
var _follow_battle_view: bool = true
var _weather_id: StringName = WeatherCatalog.CLEAR_WEATHER_ID

var _phase: float = 0.0
var _swing: float = 0.0
var _atk_wait: float = 0.0
var _manual_u: float = 0.52
var _prev_u: float = 0.0
var _flash: float = 0.0
var _dragging: bool = false
var _last_impact_triggered: bool = false
var _preview_visible: bool = true
var _dead_timer: float = 0.0
var _respawn_pop: float = 1.0
var _slash_dir: float = 1.0


func setup(host: Control) -> void:
	var arena := ARENA_SCENE.instantiate() as Control
	arena.set_script(null)
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for child in arena.get_children():
		if child.name != "BattleView3D":
			arena.remove_child(child)
			child.free()
	var view_node := arena.get_node("BattleView3D") as BattleView3D
	var sim_node: Node3D = view_node.get_node_or_null("SubViewport/World/BattleSim")
	if sim_node != null:
		sim_node.get_parent().remove_child(sim_node)
		sim_node.free()
	host.add_child(arena)
	_view = view_node
	_view.initialize()
	_view.set_post_pixel_enabled(_post_pixel_on)
	_view.sync_active(true)
	_fx.init(_view.get_world_root())
	_sfx.init(_view, [], 6)
	_setup_unit_meshes()
	_setup_guides()
	_nine_rings_overlay = Control.new()
	_nine_rings_overlay.name = "WorkbenchNineRingsOverlay"
	_nine_rings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_nine_rings_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nine_rings_overlay.visible = _show_nine_rings
	_nine_rings_overlay.draw.connect(_on_nine_rings_draw)
	arena.add_child(_nine_rings_overlay)


func _setup_unit_meshes() -> void:
	var world := _view.get_world_root()
	var default_lut := UnitAnimConfig.get_default_lut_texture()
	_unit_mat = ShaderMaterial.new()
	_unit_mat.shader = UNIT_SHADER
	var tex_arr := Texture2DArray.new()
	var img := TEX_ALBEDO_DIRT.get_image()
	if img != null:
		tex_arr.create_from_images([img])
		_unit_mat.set_shader_parameter("u_tex_a", tex_arr)
	_unit_mat.set_shader_parameter("u_anim_lut", default_lut)

	_unit_mm = MultiMesh.new()
	_unit_mm.transform_format = MultiMesh.TRANSFORM_3D
	_unit_mm.use_colors = true
	_unit_mm.use_custom_data = true
	_unit_mm.instance_count = 1
	_unit_mm.visible_instance_count = 1
	_unit_buf.resize(20)

	_unit_mmi = MultiMeshInstance3D.new()
	_unit_mmi.name = "WorkbenchUnitPreview"
	_unit_mmi.multimesh = _unit_mm
	_unit_mmi.material_override = _unit_mat
	_unit_mmi.extra_cull_margin = 16384.0
	world.add_child(_unit_mmi)

	_vessel_mat = ShaderMaterial.new()
	_vessel_mat.shader = UNIT_SHADER
	if img != null:
		_vessel_mat.set_shader_parameter("u_tex_a", tex_arr)
	_vessel_mat.set_shader_parameter("u_anim_lut", default_lut)

	_vessel_mm = MultiMesh.new()
	_vessel_mm.transform_format = MultiMesh.TRANSFORM_3D
	_vessel_mm.use_colors = true
	_vessel_mm.use_custom_data = true
	_vessel_mm.instance_count = 1
	_vessel_mm.visible_instance_count = 0
	_vessel_buf.resize(20)

	_vessel_mmi = MultiMeshInstance3D.new()
	_vessel_mmi.name = "WorkbenchAttachedVessel"
	_vessel_mmi.multimesh = _vessel_mm
	_vessel_mmi.material_override = _vessel_mat
	_vessel_mmi.visible = false
	_vessel_mmi.extra_cull_margin = 16384.0
	world.add_child(_vessel_mmi)

	_setup_dummy_mesh(world)


func _setup_dummy_mesh(world: Node3D) -> void:
	_dummy_mm = MultiMesh.new()
	_dummy_mm.transform_format = MultiMesh.TRANSFORM_3D
	_dummy_mm.use_custom_data = true
	var dummy_mesh := (
			FALLBACK_DUMMY_MONSTER.resolve_mesh_3d()
			if FALLBACK_DUMMY_MONSTER != null
			else null
	)
	if dummy_mesh != null:
		_dummy_mm.mesh = dummy_mesh
	_dummy_mm.instance_count = 1
	_dummy_mm.visible_instance_count = 1
	_dummy_buf.resize(16)

	_dummy_mmi = MultiMeshInstance3D.new()
	_dummy_mmi.name = "WorkbenchTargetDummy"
	_dummy_mmi.multimesh = _dummy_mm
	_dummy_mmi.material_override = _view.get_unit_material()
	_dummy_mmi.extra_cull_margin = 16384.0
	world.add_child(_dummy_mmi)


func _setup_guides() -> void:
	_guide_mesh = ImmediateMesh.new()
	_guide_mat = StandardMaterial3D.new()
	_guide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_guide_mat.vertex_color_use_as_albedo = true
	_guide_mat.no_depth_test = true
	_guide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_guide_mi = MeshInstance3D.new()
	_guide_mi.name = "WorkbenchDebugGuides"
	_guide_mi.mesh = _guide_mesh
	_guide_mi.material_override = _guide_mat
	_guide_mi.visible = _show_guides
	_view.get_world_root().add_child(_guide_mi)


func set_monster(monster: MonsterData) -> void:
	_player_profile = null
	_attached_vessel = null
	_monster = monster
	_reset_subject_motion()
	var mesh := _monster.resolve_mesh_3d() if _monster != null else null
	_apply_subject_mesh(mesh)
	_sync_attached_vessel_mesh()
	refresh_visuals()


func set_player_profile(profile: PlayerProfile) -> void:
	_monster = null
	_player_profile = profile
	_reset_subject_motion()
	var mesh := _player_profile.resolve_mesh_3d() if _player_profile != null else null
	_apply_subject_mesh(mesh)
	_sync_attached_vessel_mesh()
	refresh_visuals()


func set_attached_vessel(vessel: SoulVesselData) -> void:
	_attached_vessel = vessel
	_sync_attached_vessel_mesh()


func _sync_attached_vessel_mesh() -> void:
	if _vessel_mm == null or _vessel_mmi == null:
		return
	var mesh: Mesh = (
			_attached_vessel.resolve_mesh_3d()
			if (is_player_mode() and _attached_vessel != null)
			else null
	)
	if mesh != null:
		if _vessel_mm.mesh != mesh:
			_vessel_mm.mesh = mesh
		_vessel_mm.visible_instance_count = 1
		_apply_mesh_material(_vessel_mat, mesh)
		_vessel_mmi.visible = _preview_visible
	else:
		_vessel_mm.visible_instance_count = 0
		_vessel_mmi.visible = false


func _reset_subject_motion() -> void:
	_swing = 0.0
	_atk_wait = 0.0
	_flash = 0.0
	_dummy_flash = 0.0
	_dead_timer = 0.0
	_respawn_pop = 1.0
	_player_cast_pulse = 0.0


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


func _apply_subject_mesh(mesh: Mesh) -> void:
	if _unit_mm == null:
		return
	_unit_mm.mesh = mesh
	_unit_mmi.visible = _preview_visible and mesh != null
	if mesh != null:
		_apply_mesh_material(_unit_mat, mesh)


func is_player_mode() -> bool:
	return _player_profile != null and _monster == null


func load_map(map_data: MapData) -> void:
	if _view == null or map_data == null:
		return
	if map_data.stage_preset != null:
		_view.load_stage(map_data.stage_preset)
	var wid := WeatherCatalog.resolve_map_weather_id(map_data)
	_apply_weather_id(wid, true)
	refresh_visuals()


func cycle_weather() -> String:
	if _view == null:
		return ""
	var ids := WeatherCatalog.get_weather_ids()
	if ids.is_empty():
		return ""
	var idx := ids.find(_weather_id)
	var next_id := ids[(idx + 1) % ids.size()]
	_apply_weather_id(next_id, false)
	return get_weather_label()


func get_weather_label() -> String:
	var def := WeatherCatalog.get_weather(_weather_id)
	if def == null:
		def = WeatherCatalog.default_weather()
	return def.short_label


func _apply_weather_id(weather_id: StringName, immediate: bool) -> void:
	var target_id := weather_id if weather_id != &"" else WeatherCatalog.CLEAR_WEATHER_ID
	var def := WeatherCatalog.get_weather(target_id)
	if def == null:
		def = WeatherCatalog.default_weather()
		target_id = def.content_id
	_weather_id = target_id
	if _view != null:
		_view.set_weather_visual(def.visual_preset, immediate)


func set_grass_visible(enabled: bool) -> void:
	_grass_on = enabled
	if _view != null and _view._grass_sys != null:
		_view._grass_sys.configure(
				_grass_on,
				_view.grass_spacing,
				_view.grass_blade_size,
				_view.dirt_clearing_radius,
				_view.height_at
		)


func set_post_pixel_enabled(enabled: bool) -> void:
	_post_pixel_on = enabled
	if _view != null:
		_view.set_post_pixel_enabled(enabled)


func is_post_pixel_enabled() -> bool:
	return _post_pixel_on


func get_battle_view_height() -> float:
	if _view != null:
		return _view.get_default_view_height()
	return BattleView3D.BASE_VIEW_H


func reset_to_battle_view() -> void:
	_follow_battle_view = true
	_view_h = get_battle_view_height()


func set_view_height(height: float) -> void:
	_follow_battle_view = false
	var max_h := maxf(32.0, get_battle_view_height())
	_view_h = clampf(height, 4.5, max_h)


func set_anim_mode(mode: AnimMode) -> void:
	_anim_mode = mode
	if mode == AnimMode.SINGLE_ATTACK or mode == AnimMode.ATTACK_LOOP:
		_swing = 1.0
		_prev_u = 0.0
		_atk_wait = 0.45


func trigger_single_attack() -> void:
	_anim_mode = AnimMode.SINGLE_ATTACK
	_swing = 1.0
	_prev_u = 0.0


func set_manual_u(u: float) -> void:
	_manual_u = clampf(u, 0.0, 1.0)
	_anim_mode = AnimMode.MANUAL_ATTACK


func set_time_scale(scale_val: float) -> void:
	_time_scale = clampf(scale_val, 0.1, 2.0)


func set_guides_visible(enabled: bool) -> void:
	_show_guides = enabled
	if enabled:
		_rebuild_guides()
	if _guide_mi != null:
		_guide_mi.visible = enabled and _preview_visible


func set_nine_rings_visible(enabled: bool) -> void:
	_show_nine_rings = enabled
	if _nine_rings_overlay != null:
		_nine_rings_overlay.visible = enabled
		if enabled:
			_nine_rings_overlay.queue_redraw()


func refresh_nine_rings_overlay() -> void:
	if _nine_rings_overlay != null and _show_nine_rings:
		_nine_rings_overlay.queue_redraw()


func set_dummy_visible(enabled: bool) -> void:
	_show_dummy = enabled
	if _dummy_mmi != null:
		_dummy_mmi.visible = enabled and _preview_visible


func trigger_hit_flash() -> void:
	_flash = 1.0


func trigger_shatter() -> void:
	if _view == null or (_monster == null and _player_profile == null):
		return
	var sc := _current_visual_scale()
	var col := _monster.debris_color if _monster != null else Color(0.55, 0.85, 1.0, 1.0)
	var hh := _current_hit_height()
	_dead_timer = DEATH_RESPAWN_DELAY
	_respawn_pop = 0.0
	_flash = 0.0
	_swing = 0.0
	if _unit_mmi != null:
		_unit_mmi.visible = false
	if _vessel_mmi != null:
		_vessel_mmi.visible = false
	var yaw := deg_to_rad(_yaw_degrees)
	var default_knock := Vector3(-sin(yaw), 0.35, -cos(yaw)).normalized() * 2.4
	var pos := Vector3(0.0, _view.height_at(0.0, 0.0) + hh * 0.45, 0.0)
	_fx.spawn_shatter(pos, sc, col, default_knock)
	_sfx.play("kill", 0.42)


func trigger_cue_demo(tag: String, on_subject: bool = false, restart_swing: bool = true) -> String:
	if _view == null:
		return ""
	var cue_def := BattleCuePresets.get_def(tag)
	if cue_def == null:
		return ""
	var origin3 := Vector3(0.0, _view.height_at(0.0, 0.0), 0.0)
	var subject_hh := _current_hit_height()
	var target_pos := origin3 if on_subject else _dummy_pos
	var hit_hh := subject_hh if on_subject else 0.65
	var hit_pos := target_pos + Vector3(0.0, hit_hh, 0.0)
	if on_subject:
		_flash = 0.9
	else:
		_start_dummy_hit(restart_swing)
		_spawn_cast_preview(cue_def, tag, origin3, hit_pos)
	if cue_def.kind == BattleCueDef.Kind.RING_PARTICLES:
		var use_origin := on_subject or _is_self_status(tag)
		_spawn_ring_preview(cue_def, origin3, target_pos, subject_hh, use_origin)
	else:
		_spawn_impact_preview(cue_def, origin3, hit_pos, subject_hh, on_subject)

	if not cue_def.sfx_name.is_empty():
		_sfx.play(cue_def.sfx_name, cue_def.sfx_volume)
	return cue_def.display_name if not cue_def.display_name.is_empty() else tag


func _start_dummy_hit(restart_swing: bool) -> void:
	if restart_swing:
		if is_player_mode():
			_player_cast_pulse = 0.48
		else:
			_swing = 1.0
	_dummy_flash = 0.9


func _spawn_impact_preview(
		cue_def: BattleCueDef,
		origin3: Vector3,
		hit_pos: Vector3,
		subject_hh: float,
		on_subject: bool
) -> void:
	var target_pos := origin3 if on_subject else _dummy_pos
	match cue_def.kind:
		BattleCueDef.Kind.CLAW_SLASH:
			_slash_dir = -_slash_dir
			var rad_mult := clampf(cue_def.radius / 1.2, 0.60, 1.65)
			_fx.spawn_claw_slash(
					hit_pos,
					_slash_dir,
					clampf(_current_visual_scale() * 1.45 * rad_mult, 1.0, 2.4),
					cue_def.color
			)
			_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
		BattleCueDef.Kind.GROUND_SLAM:
			_fx.spawn_ground_slam(target_pos, cue_def.radius, cue_def)
			_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
		BattleCueDef.Kind.LIGHTNING_BOLT:
			_spawn_bolt_preview(cue_def, origin3, hit_pos, subject_hh, on_subject)
		BattleCueDef.Kind.TRIDENT_THRUST:
			_spawn_thrust_preview(cue_def, origin3, target_pos, hit_pos, on_subject)
		BattleCueDef.Kind.POISON_BUBBLES:
			_fx.spawn_poison(hit_pos, _current_visual_scale() if on_subject else 1.0, cue_def)


func _is_self_status(tag: String) -> bool:
	return tag == "Cue.Status.Heal" or tag == "Cue.Status.Shield"


func _spawn_cast_preview(
		cue_def: BattleCueDef,
		tag: String,
		origin3: Vector3,
		hit_pos: Vector3
) -> void:
	var cast_tint := (
			cue_def.spark_color
			if cue_def.color.is_equal_approx(Color.WHITE)
			else cue_def.color
	)
	var cast_origin := _current_cast_origin(origin3)
	var is_self_status := _is_self_status(tag)
	if (
			is_self_status
			or cue_def.kind == BattleCueDef.Kind.GROUND_SLAM
			or cue_def.kind == BattleCueDef.Kind.LIGHTNING_BOLT
			or cue_def.kind == BattleCueDef.Kind.TRIDENT_THRUST
	):
		_fx.spawn_cast_motes(cast_origin, cast_tint * 1.35, 4)
	else:
		_fx.spawn_wisp_streak(cast_origin, hit_pos, cast_tint * 1.45, 0.12, 1.05)


func _spawn_bolt_preview(
		cue_def: BattleCueDef,
		origin3: Vector3,
		hit_pos: Vector3,
		subject_hh: float,
		on_subject: bool
) -> void:
	var cast_pos := (
			(origin3 + Vector3(0.0, maxf(subject_hh, 1.15), 0.0))
			if not on_subject
			else (_dummy_pos + Vector3(0.0, 1.15, 0.0))
	)
	_fx.spawn_bolt(cast_pos, hit_pos, cue_def.color, cue_def.duration)
	_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)


func _spawn_thrust_preview(
		cue_def: BattleCueDef,
		origin3: Vector3,
		target_pos: Vector3,
		hit_pos: Vector3,
		on_subject: bool
) -> void:
	var thrust_from := origin3 if not on_subject else _dummy_pos
	var thrust_to := target_pos if not on_subject else origin3
	_fx.spawn_trident_thrust(thrust_from, thrust_to, cue_def)
	_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)


func _spawn_ring_preview(
		cue_def: BattleCueDef,
		origin3: Vector3,
		target_pos: Vector3,
		subject_hh: float,
		use_origin: bool
) -> void:
	var ring_pos := origin3 if use_origin else target_pos
	var ring_hit := ring_pos + Vector3(0.0, subject_hh if ring_pos == origin3 else 0.65, 0.0)
	_fx.spawn_ring(ring_pos, cue_def.radius, cue_def)
	_fx.spawn_status_particles(ring_hit, cue_def.spark_count, cue_def.color, 1.9)


func trigger_loot_demo() -> void:
	if _view == null:
		return
	var origin3 := Vector3(0.0, _view.height_at(0.0, 0.0), 0.0)
	var drop_a := _dummy_pos
	var drop_b := Vector3(
			-_dummy_pos.x * 0.85,
			_view.height_at(-_dummy_pos.x * 0.85, _dummy_pos.z * 0.7),
			_dummy_pos.z * 0.7
	)
	_fx.spawn_loot_drop(drop_a, origin3, LOOT_NORMAL, 0)
	_fx.spawn_loot_drop(drop_b, origin3, LOOT_BOSS, 2)
	_sfx.play("loot", 0.55)


func active_anim_config() -> UnitAnimConfig:
	if _monster != null and _monster.anim_config != null:
		return _monster.anim_config
	return _fallback_anim


func current_attack_u() -> float:
	if _anim_mode == AnimMode.MANUAL_ATTACK:
		return _manual_u
	if _swing <= 0.001:
		return 0.0
	return clampf(1.0 - _swing, 0.0, 1.0)


func current_attack_phase_label() -> String:
	var cfg := active_anim_config()
	var u := current_attack_u()
	if _anim_mode != AnimMode.MANUAL_ATTACK and _swing <= 0.001:
		return "待机 / 间隔"
	if absf(u - cfg.attack_impact_u) <= 0.03:
		return "★ 命中帧 Impact (u=%.2f)" % u
	if u < cfg.attack_windup:
		return "蓄力 Windup (u=%.2f)" % u
	if u <= cfg.attack_strike:
		return "爆发 Strike (u=%.2f)" % u
	return "收招 Recovery (u=%.2f)" % u


func handle_viewport_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_yaw_degrees = wrapf(_yaw_degrees + mm.relative.x * 0.65, -180.0, 180.0)


func refresh_visuals() -> void:
	if _unit_mat != null:
		active_anim_config().apply_to_material(_unit_mat)
	_rebuild_guides()


func step(delta: float) -> void:
	if _view == null:
		return
	var dt := minf(delta, 0.05) * _time_scale
	var cfg := active_anim_config()
	if _unit_mat != null:
		cfg.apply_to_material(_unit_mat)

	var mv := _advance_animation(dt, cfg)
	_flash = maxf(0.0, _flash - dt * cfg.flash_decay)
	_dummy_flash = maxf(0.0, _dummy_flash - dt * 4.5)
	if _player_cast_pulse > 0.0:
		_player_cast_pulse = maxf(0.0, _player_cast_pulse - dt * 2.6)
	_advance_respawn(dt)

	_vessel_spin_phase = fposmod(
			_vessel_spin_phase + dt * BattleWorldPresenter.VESSEL_SPIN_SPEED,
			TAU
	)

	_push_unit_buffers(mv)
	_push_attached_vessel_buffer()
	_push_dummy_buffer()
	_fx.step(dt, _view.height_at)
	_view.step_visuals(dt, false)
	_view._rig.update_ortho_camera(get_view_height(), Vector3(0.0, 0.45, 0.0))
	_view._rig.sync_frame_uniforms()
	refresh_nine_rings_overlay()


func _advance_animation(dt: float, cfg: UnitAnimConfig) -> float:
	var mv: float = 0.0
	_last_impact_triggered = false
	match _anim_mode:
		AnimMode.IDLE:
			_phase += dt * 2.0
			_swing = 0.0
		AnimMode.MOVE:
			var spd := (
					_monster.move_speed * BattleWorldPresenter.LOGIC_TO_3D_SCALE
					if _monster != null
					else 2.4
			)
			_phase += dt * maxf(spd, 0.8) * cfg.move_phase_scale
			_swing = 0.0
			mv = 1.0
		AnimMode.ATTACK_LOOP:
			_advance_attack_loop(dt, cfg)
		AnimMode.SINGLE_ATTACK:
			_phase += dt * 2.0
			if _swing > 0.0:
				_swing = maxf(0.0, _swing - dt * cfg.attack_speed)
				_check_impact_crossing(cfg)
		AnimMode.MANUAL_ATTACK:
			_swing = clampf(1.0 - _manual_u, 0.0, 1.0)
			if absf(_manual_u - cfg.attack_impact_u) <= 0.025 and _dummy_flash < 0.2:
				_dummy_flash = 0.65

	return mv


func _advance_attack_loop(dt: float, cfg: UnitAnimConfig) -> void:
	_phase += dt * 2.2
	if _swing > 0.0:
		_swing = maxf(0.0, _swing - dt * cfg.attack_speed)
		_check_impact_crossing(cfg)
	else:
		_atk_wait -= dt
		if _atk_wait <= 0.0:
			_swing = 1.0
			_prev_u = 0.0
			_atk_wait = 0.50


func _advance_respawn(dt: float) -> void:
	if _dead_timer > 0.0:
		_dead_timer = maxf(0.0, _dead_timer - dt)
		if _dead_timer <= 0.0:
			_respawn_pop = 0.15
			if _unit_mmi != null:
				_unit_mmi.visible = _preview_visible and (_unit_mm != null and _unit_mm.mesh != null)
			if _vessel_mmi != null:
				_vessel_mmi.visible = (
						_preview_visible
						and (_vessel_mm != null and _vessel_mm.visible_instance_count > 0)
				)
	elif _respawn_pop < 1.0:
		_respawn_pop = minf(1.0, _respawn_pop + dt / 0.16)


func _first_monster_soul_cue_tag() -> String:
	if _monster == null:
		return ""
	for soul in _monster.soul_list():
		for cue_tag in soul.declared_cues():
			var tag := String(cue_tag)
			if not tag.is_empty() and BattleCuePresets.get_def(tag) != null:
				return tag
		var passive_tag := _passive_cue_tag(soul)
		if not passive_tag.is_empty():
			return passive_tag
	return ""


func _passive_cue_tag(soul: SoulData) -> String:
	for effect in soul.passive_effects():
		if effect == null:
			continue
		for cue_tag in effect.application_cue_tags:
			var tag := String(cue_tag)
			if not tag.is_empty() and BattleCuePresets.get_def(tag) != null:
				return tag
	return ""


func _check_impact_crossing(cfg: UnitAnimConfig) -> void:
	var u := clampf(1.0 - _swing, 0.0, 1.0)
	if _prev_u < cfg.attack_impact_u and u >= cfg.attack_impact_u:
		_last_impact_triggered = true
		_dummy_flash = 1.0
		if _show_dummy:
			var soul_cue := _first_monster_soul_cue_tag()
			if not soul_cue.is_empty() and BattleCuePresets.get_def(soul_cue) != null:
				trigger_cue_demo(soul_cue, false, false)
			else:
				var hit_pos := _dummy_pos + Vector3(0.0, 0.65, 0.0)
				var col := Color(
						0.45,
						0.95,
						1.0,
						1.0
				) if (_monster != null and _monster.unit_kind == MonsterData.UnitKind.FRIEND) else Color(
						1.0,
						0.72,
						0.35,
						1.0
				)
				_fx.spawn_sparks(hit_pos, 10, col, 4.2)
	_prev_u = u


func _current_cast_origin(origin3: Vector3) -> Vector3:
	return origin3 + Vector3(0.0, maxf(_current_hit_height(), 0.9), 0.0)


func _current_visual_scale() -> float:
	if _monster != null:
		return _monster.visual_scale
	if _player_profile != null:
		return _player_profile.visual_scale
	return 1.0


func _current_hit_height() -> float:
	if _monster != null:
		return _monster.hit_height
	return 0.85


func _current_body_radius_3d() -> float:
	if _monster != null:
		return _monster.body_radius * BattleWorldPresenter.LOGIC_TO_3D_SCALE
	return 6.0 * BattleWorldPresenter.LOGIC_TO_3D_SCALE


func _push_unit_buffers(mv: float) -> void:
	if _unit_mm == null or _unit_mm.mesh == null:
		return
	var pop_ease := 1.0 - pow(1.0 - clampf(_respawn_pop, 0.0, 1.0), 3.0)
	var sc := _current_visual_scale() * pop_ease
	var yaw := deg_to_rad(_yaw_degrees)
	var cy := cos(yaw) * sc
	var sy := sin(yaw) * sc
	var eff_mv := (
			(2.0 + _player_cast_pulse * 0.58)
			if (is_player_mode() and _player_cast_pulse > 0.005)
			else mv
	)
	var py := _view.height_at(0.0, 0.0)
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
	_unit_buf[16] = _phase
	_unit_buf[17] = _swing
	_unit_buf[18] = _flash
	_unit_buf[19] = eff_mv
	_unit_mm.buffer = _unit_buf


func _push_attached_vessel_buffer() -> void:
	if (
			_vessel_mmi == null
			or _vessel_mm == null
			or _vessel_mm.mesh == null
			or not _vessel_mmi.visible
			or _attached_vessel == null
	):
		return
	var p_sc := _player_profile.visual_scale if _player_profile != null else 1.0
	var hover_y := BattleWorldPresenter.VESSEL_HOVER_HEIGHT * p_sc
	var orbit_r := BattleWorldPresenter.VESSEL_ORBIT_RADIUS * p_sc
	var world_ang := deg_to_rad(_yaw_degrees) + PI - 1.18
	var vx := sin(world_ang) * orbit_r
	var vz := cos(world_ang) * orbit_r
	var vy := _view.height_at(0.0, 0.0) + hover_y
	var v_yaw := fposmod(deg_to_rad(_yaw_degrees) + _vessel_spin_phase, TAU)
	var sc := clampf(_attached_vessel.visual_scale, 0.2, 3.0) * p_sc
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
	_vessel_buf[16] = _phase
	_vessel_buf[17] = 0.0
	_vessel_buf[18] = 0.0
	_vessel_buf[19] = 0.0
	_vessel_mm.buffer = _vessel_buf


func _push_dummy_buffer() -> void:
	if _dummy_mm == null or _dummy_mm.mesh == null or not _show_dummy:
		return
	var body_r := _current_body_radius_3d()
	var dummy_r := (
			FALLBACK_DUMMY_MONSTER.body_radius * BattleWorldPresenter.LOGIC_TO_3D_SCALE
			if FALLBACK_DUMMY_MONSTER != null
			else 0.42
	)
	var near1_r := NineRings.ring_visual_outer_radius(1) * BattleWorldPresenter.LOGIC_TO_3D_SCALE
	var dist := maxf(near1_r - dummy_r, body_r + dummy_r + 0.2)
	var dummy_ang := -PixelViewportRig.CAM_YAW
	var dx := sin(dummy_ang) * dist
	var dz := cos(dummy_ang) * dist
	var dy := _view.height_at(dx, dz)
	_dummy_pos = Vector3(dx, dy, dz)
	var sc: float = 0.95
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
	_dummy_buf[12] = _phase * 0.6
	_dummy_buf[13] = 0.0
	_dummy_buf[14] = _dummy_flash
	_dummy_buf[15] = 0.0
	_dummy_mm.buffer = _dummy_buf


func _rebuild_guides() -> void:
	if _guide_mesh == null or _view == null:
		return
	_guide_mesh.clear_surfaces()
	if not _show_guides or (_monster == null and _player_profile == null):
		return
	_guide_mesh.surface_begin(Mesh.PRIMITIVE_LINES)

	var body_r := _current_body_radius_3d()
	var ground_y := _view.height_at(0.0, 0.0)
	var hit_y := ground_y + _current_hit_height()
	var body_col := Color(
			0.35,
			0.95,
			0.55,
			0.90
	) if (
			is_player_mode()
			or (_monster != null and _monster.unit_kind == MonsterData.UnitKind.FRIEND)
	) else Color(
			1.0,
			0.45,
			0.35,
			0.90
	)
	_draw_ground_circle(body_r, 36, body_col)

	_draw_engage_guide()

	var hit_col := Color(1.0, 0.92, 0.35, 0.95)
	_guide_mesh.surface_set_color(hit_col)
	_guide_mesh.surface_add_vertex(Vector3(0.0, ground_y + 0.03, 0.0))
	_guide_mesh.surface_add_vertex(Vector3(0.0, hit_y, 0.0))
	_guide_mesh.surface_add_vertex(Vector3(-0.35, hit_y, 0.0))
	_guide_mesh.surface_add_vertex(Vector3(0.35, hit_y, 0.0))
	_guide_mesh.surface_add_vertex(Vector3(0.0, hit_y, -0.35))
	_guide_mesh.surface_add_vertex(Vector3(0.0, hit_y, 0.35))

	_draw_height_guide(ground_y, hit_y, body_r)

	_guide_mesh.surface_end()


func _draw_engage_guide() -> void:
	if _monster != null:
		var engage_r := _monster.effective_engage_ring()
		var outer_r := (
				NineRings.ring_visual_outer_radius(engage_r)
				* BattleWorldPresenter.LOGIC_TO_3D_SCALE
		)
		_draw_ground_circle(outer_r, 48, Color(0.40, 0.82, 1.0, 0.72))
		var inner_r := NineRings.ring_inner_radius(engage_r) * BattleWorldPresenter.LOGIC_TO_3D_SCALE
		if inner_r > 0.05:
			_draw_ground_circle(inner_r, 40, Color(0.40, 0.82, 1.0, 0.35))


func _draw_height_guide(ground_y: float, hit_y: float, body_r: float) -> void:
	var top_h := get_mesh_top_height()
	if top_h > 0.001:
		var top_y := ground_y + top_h
		var top_col := Color(1.0, 0.34, 0.88, 0.98)
		var r := clampf(body_r * 0.45, 0.28, 0.85)
		_guide_mesh.surface_set_color(top_col)
		if top_y > hit_y:
			_guide_mesh.surface_add_vertex(Vector3(0.0, hit_y, 0.0))
			_guide_mesh.surface_add_vertex(Vector3(0.0, top_y, 0.0))
		var p_n := Vector3(0.0, top_y, -r)
		var p_e := Vector3(r, top_y, 0.0)
		var p_s := Vector3(0.0, top_y, r)
		var p_w := Vector3(-r, top_y, 0.0)
		_guide_mesh.surface_add_vertex(p_n)
		_guide_mesh.surface_add_vertex(p_e)
		_guide_mesh.surface_add_vertex(p_e)
		_guide_mesh.surface_add_vertex(p_s)
		_guide_mesh.surface_add_vertex(p_s)
		_guide_mesh.surface_add_vertex(p_w)
		_guide_mesh.surface_add_vertex(p_w)
		_guide_mesh.surface_add_vertex(p_n)
		_guide_mesh.surface_add_vertex(p_w)
		_guide_mesh.surface_add_vertex(p_e)
		_guide_mesh.surface_add_vertex(p_n)
		_guide_mesh.surface_add_vertex(p_s)


func _draw_ground_circle(radius: float, segs: int, col: Color) -> void:
	_guide_mesh.surface_set_color(col)
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var x0 := cos(a0) * radius
		var z0 := sin(a0) * radius
		var x1 := cos(a1) * radius
		var z1 := sin(a1) * radius
		_guide_mesh.surface_add_vertex(Vector3(x0, _view.height_at(x0, z0) + 0.04, z0))
		_guide_mesh.surface_add_vertex(Vector3(x1, _view.height_at(x1, z1) + 0.04, z1))


func _nine_ring_color(ring: int) -> Color:
	if ring <= 3:
		return Color(0.32, 0.84, 1.0, 1.0)
	if ring <= 6:
		return Color(1.0, 0.84, 0.34, 1.0)
	return Color(0.96, 0.50, 0.36, 1.0)


func _on_nine_rings_draw() -> void:
	if not _show_nine_rings or _view == null or _nine_rings_overlay == null:
		return
	var vp_sz := _view.get_viewport_size()
	if vp_sz.x < 1 or vp_sz.y < 1:
		return
	var fnt := _nine_rings_overlay.get_theme_default_font()
	var segs: int = 64
	var label_ang := PI * 0.25
	var scale_3d := BattleWorldPresenter.LOGIC_TO_3D_SCALE
	var core_r_m := NineRings.core_radius() * scale_3d
	var core_col := Color(0.86, 0.92, 0.96, 0.62)
	var core_pts := PackedVector2Array()
	core_pts.resize(segs + 1)
	for i in range(segs + 1):
		var ang := TAU * float(i) / float(segs)
		var wx := cos(ang) * core_r_m
		var wz := sin(ang) * core_r_m
		core_pts[i] = _view.world_to_screen(Vector3(wx, _view.height_at(wx, wz) + 0.05, wz))
	_nine_rings_overlay.draw_polyline(core_pts, core_col, 1.3, true)
	if fnt != null:
		var clx := cos(label_ang) * (core_r_m * 0.62)
		var clz := sin(label_ang) * (core_r_m * 0.62)
		var clp := _view.world_to_screen(Vector3(clx, _view.height_at(clx, clz) + 0.05, clz))
		var cl_pos := Vector2(clp.x - 24.0, clp.y + 4.0)
		_nine_rings_overlay.draw_string_outline(
				fnt, cl_pos, "模型圈", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 10, 3, Color(0.04, 0.06, 0.09, 0.92)
		)
		_nine_rings_overlay.draw_string(
				fnt, cl_pos, "模型圈", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 10, Color(0.86, 0.92, 0.96, 0.78)
		)
	_draw_ring_boundaries(scale_3d, segs)
	_draw_ring_labels(fnt, scale_3d, label_ang)


func _draw_ring_boundaries(scale_3d: float, segs: int) -> void:
	for r in range(1, NineRings.RING_COUNT):
		var rad_m := NineRings.ring_outer_radius(r) * scale_3d
		var base_col := _nine_ring_color(r)
		var is_tier_edge := (r == 3 or r == 6 or r == 8)
		var line_col := Color(base_col.r, base_col.g, base_col.b, 0.78 if is_tier_edge else 0.42)
		var line_w := 1.8 if is_tier_edge else 1.1
		var pts := PackedVector2Array()
		pts.resize(segs + 1)
		for i in range(segs + 1):
			var ang := TAU * float(i) / float(segs)
			var wx := cos(ang) * rad_m
			var wz := sin(ang) * rad_m
			pts[i] = _view.world_to_screen(Vector3(wx, _view.height_at(wx, wz) + 0.05, wz))
		_nine_rings_overlay.draw_polyline(pts, line_col, line_w, true)


func _draw_ring_labels(fnt: Font, scale_3d: float, label_ang: float) -> void:
	if fnt != null:
		var ring_w_m := NineRings.ring_width() * scale_3d
		for r in range(1, NineRings.RING_COUNT + 1):
			var base_col := _nine_ring_color(r)
			var is_tier_end := (r == 3 or r == 6 or r == 9)
			var label_r := NineRings.ring_inner_radius(r) * scale_3d + 0.5 * ring_w_m
			var lx := cos(label_ang) * label_r
			var lz := sin(label_ang) * label_r
			var lp := _view.world_to_screen(Vector3(lx, _view.height_at(lx, lz) + 0.05, lz))
			var label_pos := Vector2(lp.x - 24.0, lp.y + 4.0)
			var ring_lbl := NineRings.ring_name(r)
			_nine_rings_overlay.draw_string_outline(
					fnt, label_pos, ring_lbl, HORIZONTAL_ALIGNMENT_CENTER, 48.0, 11, 3,
					Color(0.04, 0.06, 0.09, 0.92)
			)
			_nine_rings_overlay.draw_string(
					fnt, label_pos, ring_lbl, HORIZONTAL_ALIGNMENT_CENTER, 48.0, 11,
					Color(base_col.r, base_col.g, base_col.b, 0.95 if is_tier_end else 0.80)
			)


func get_view() -> BattleView3D:
	return _view


func get_fx() -> BattleFxPool:
	return _fx


func get_sfx() -> BattleSfxPool:
	return _sfx


func get_mesh_top_height() -> float:
	var mesh: Mesh = (
			_monster.resolve_mesh_3d()
			if _monster != null
			else (_player_profile.resolve_mesh_3d() if _player_profile != null else null)
	)
	if mesh == null:
		return 0.0
	return maxf(0.0, mesh.get_aabb().end.y) * _current_visual_scale()


func get_view_height() -> float:
	if _follow_battle_view:
		return get_battle_view_height()
	return _view_h


func get_time_scale() -> float:
	return _time_scale


func set_preview_visible(visible_on: bool) -> void:
	_preview_visible = visible_on
	if not visible_on:
		_dead_timer = 0.0
		_respawn_pop = 1.0
	_refresh_subject_visibility(visible_on)
	if _dummy_mmi != null:
		_dummy_mmi.visible = visible_on and _show_dummy
	if _guide_mi != null:
		_guide_mi.visible = visible_on and _show_guides


func _refresh_subject_visibility(visible_on: bool) -> void:
	if _unit_mmi != null:
		_unit_mmi.visible = (
				visible_on
				and _dead_timer <= 0.0
				and (_unit_mm != null and _unit_mm.mesh != null)
		)
	if _vessel_mmi != null:
		_vessel_mmi.visible = (
				visible_on
				and _dead_timer <= 0.0
				and (_vessel_mm != null and _vessel_mm.visible_instance_count > 0)
		)
