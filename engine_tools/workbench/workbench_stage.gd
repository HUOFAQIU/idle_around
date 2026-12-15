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
const LOOT_NORMAL := Color(0.55, 2.15, 1.95, 0.92)
const LOOT_BOSS := Color(2.20, 0.95, 2.60, 0.96)
const DEATH_RESPAWN_DELAY: float = 1.1

var _effects := WorkbenchStageFx.new()
var _guides := WorkbenchStageGuides.new()
var _renderer := WorkbenchStageRenderer.new()
var _view: BattleView3D
var _fx := BattleFxPool.new()
var _sfx := BattleSfxPool.new()


var _fallback_anim := UnitAnimConfig.new()
var _anim_mode: AnimMode = AnimMode.IDLE
var _time_scale: float = 1.0
var _grass_on: bool = true
var _post_pixel_on: bool = true
var _view_h: float = BattleView3D.BASE_VIEW_H
var _follow_battle_view: bool = true
var _weather_id: StringName = WeatherCatalog.CLEAR_WEATHER_ID

var _atk_wait: float = 0.0
var _manual_u: float = 0.52
var _prev_u: float = 0.0
var _dragging: bool = false
var _last_impact_triggered: bool = false
var _suppress_impact_cue: bool = false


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
	_effects.renderer = _renderer
	_effects.pool = _fx
	_renderer.view = _view
	_renderer.setup_unit_meshes()
	_guides.renderer = _renderer
	_guides.setup_guides()
	_guides.nine_rings_overlay = Control.new()
	_guides.nine_rings_overlay.name = "WorkbenchNineRingsOverlay"
	_guides.nine_rings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_guides.nine_rings_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guides.nine_rings_overlay.visible = _guides.show_nine_rings
	_guides.nine_rings_overlay.draw.connect(_guides.on_nine_rings_draw)
	arena.add_child(_guides.nine_rings_overlay)


func set_monster(monster: MonsterData) -> void:
	_renderer.player_profile = null
	_renderer.attached_vessel = null
	_renderer.monster = monster
	_reset_subject_motion()
	var mesh := _renderer.monster.resolve_mesh_3d() if _renderer.monster != null else null
	_renderer.apply_subject_mesh(mesh)
	_renderer.sync_attached_vessel_mesh()
	refresh_visuals()


func set_player_profile(profile: PlayerProfile) -> void:
	_renderer.monster = null
	_renderer.player_profile = profile
	_reset_subject_motion()
	var prof := _renderer.player_profile
	var mesh := prof.resolve_mesh_3d() if prof != null else null
	_renderer.apply_subject_mesh(mesh)
	_renderer.sync_attached_vessel_mesh()
	refresh_visuals()


func set_attached_vessel(vessel: SoulVesselData) -> void:
	_renderer.attached_vessel = vessel
	_renderer.sync_attached_vessel_mesh()


func set_dummy_monster(monster: MonsterData) -> void:
	_renderer.set_dummy_monster(monster)


func _reset_subject_motion() -> void:
	_renderer.swing = 0.0
	_atk_wait = 0.0
	_renderer.flash = 0.0
	_renderer.dummy_flash = 0.0
	_renderer.dead_timer = 0.0
	_renderer.respawn_pop = 1.0
	_renderer.player_cast_pulse = 0.0


func is_player_mode() -> bool:
	return _renderer.uses_player_mesh()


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
		_suppress_impact_cue = false
		_renderer.swing = 1.0
		_prev_u = 0.0
		_atk_wait = 0.45


func trigger_single_attack() -> void:
	_anim_mode = AnimMode.SINGLE_ATTACK
	_suppress_impact_cue = false
	_renderer.swing = 1.0
	_prev_u = 0.0


func set_manual_u(u: float) -> void:
	_manual_u = clampf(u, 0.0, 1.0)
	_anim_mode = AnimMode.MANUAL_ATTACK


func set_time_scale(scale_val: float) -> void:
	_time_scale = clampf(scale_val, 0.1, 2.0)


func set_guides_visible(enabled: bool) -> void:
	_guides.show_guides = enabled
	if enabled:
		_guides.rebuild_guides()
	if _guides.guide_mi != null:
		_guides.guide_mi.visible = enabled and _renderer.preview_visible


func set_nine_rings_visible(enabled: bool) -> void:
	_guides.show_nine_rings = enabled
	if _guides.nine_rings_overlay != null:
		_guides.nine_rings_overlay.visible = enabled
		if enabled:
			_guides.nine_rings_overlay.queue_redraw()


func refresh_nine_rings_overlay() -> void:
	if _guides.nine_rings_overlay != null and _guides.show_nine_rings:
		_guides.nine_rings_overlay.queue_redraw()


func set_dummy_visible(enabled: bool) -> void:
	_renderer.show_dummy = enabled
	_renderer.refresh_dummy_visibility()


func trigger_hit_flash() -> void:
	_renderer.flash = 1.0


func trigger_dummy_shatter() -> void:
	if _view == null:
		return
	var sc := _renderer.dummy_visual_scale()
	var col := _renderer.dummy_debris_color()
	var hh := _renderer.dummy_hit_height()
	_renderer.dummy_dead_timer = DEATH_RESPAWN_DELAY
	_renderer.dummy_respawn_pop = 0.0
	_renderer.dummy_flash = 0.0
	if _renderer.dummy_mmi != null:
		_renderer.dummy_mmi.visible = false
	var pos := _renderer.dummy_pos + Vector3(0.0, hh * 0.45, 0.0)
	var away := Vector3(_renderer.dummy_pos.x, 0.0, _renderer.dummy_pos.z)
	var dir := away.normalized() if away.length_squared() > 0.001 else Vector3(1.0, 0.0, 0.0)
	var default_knock := (dir + Vector3(0.0, 0.35, 0.0)).normalized() * 2.4
	_fx.spawn_shatter(pos, sc, col, default_knock)
	_sfx.play("kill", 0.42)


func trigger_shatter() -> void:
	if _view == null or (_renderer.monster == null and _renderer.player_profile == null):
		return
	var sc := _renderer.current_visual_scale()
	var m := _renderer.monster
	var col := m.debris_color if m != null else Color(0.55, 0.85, 1.0, 1.0)
	var hh := _renderer.current_hit_height()
	_renderer.dead_timer = DEATH_RESPAWN_DELAY
	_renderer.respawn_pop = 0.0
	_renderer.flash = 0.0
	_renderer.swing = 0.0
	if _renderer.unit_mmi != null:
		_renderer.unit_mmi.visible = false
	if _renderer.vessel_mmi != null:
		_renderer.vessel_mmi.visible = false
	var yaw := deg_to_rad(_renderer.yaw_degrees)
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
	var subject_hh := _renderer.current_hit_height()
	var target_pos := origin3 if on_subject else _renderer.dummy_pos
	var hit_hh := subject_hh if on_subject else _renderer.dummy_hit_height()
	var hit_pos := target_pos + Vector3(0.0, hit_hh, 0.0)
	if on_subject:
		_renderer.flash = 0.9
	else:
		_trigger_dummy_cue_cast(cue_def, tag, origin3, hit_pos, restart_swing)
	if cue_def.kind == BattleCueDef.Kind.RING_PARTICLES:
		var use_origin := on_subject or _effects.is_self_status(tag)
		_effects.spawn_ring_preview(cue_def, origin3, target_pos, use_origin)
	else:
		_effects.spawn_impact_preview(cue_def, origin3, hit_pos, subject_hh, on_subject)

	if not cue_def.sfx_name.is_empty():
		_sfx.play(cue_def.sfx_name, cue_def.sfx_volume)
	return cue_def.display_name if not cue_def.display_name.is_empty() else tag


func _trigger_dummy_cue_cast(
		cue_def: BattleCueDef,
		tag: String,
		origin3: Vector3,
		hit_pos: Vector3,
		restart_swing: bool
) -> void:
	if restart_swing:
		_suppress_impact_cue = true
		_prev_u = 0.0
	_effects.start_dummy_hit(restart_swing)
	_effects.spawn_cast_preview(cue_def, tag, origin3, hit_pos)


func trigger_loot_demo() -> void:
	if _view == null:
		return
	var origin3 := Vector3(0.0, _view.height_at(0.0, 0.0), 0.0)
	var drop_a := _renderer.dummy_pos
	var drop_b := Vector3(
			-_renderer.dummy_pos.x * 0.85,
			_view.height_at(-_renderer.dummy_pos.x * 0.85, _renderer.dummy_pos.z * 0.7),
			_renderer.dummy_pos.z * 0.7
	)
	_fx.spawn_loot_drop(drop_a, origin3, LOOT_NORMAL, 0)
	_fx.spawn_loot_drop(drop_b, origin3, LOOT_BOSS, 2)
	_sfx.play("loot", 0.55)


func active_anim_config() -> UnitAnimConfig:
	if _renderer.monster != null and _renderer.monster.anim_config != null:
		return _renderer.monster.anim_config
	return _fallback_anim


func current_attack_u() -> float:
	if _anim_mode == AnimMode.MANUAL_ATTACK:
		return _manual_u
	if _renderer.swing <= 0.001:
		return 0.0
	return clampf(1.0 - _renderer.swing, 0.0, 1.0)


func current_attack_phase_label() -> String:
	var cfg := active_anim_config()
	var u := current_attack_u()
	if _anim_mode != AnimMode.MANUAL_ATTACK and _renderer.swing <= 0.001:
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
		_renderer.yaw_degrees = wrapf(_renderer.yaw_degrees + mm.relative.x * 0.65, -180.0, 180.0)


func refresh_visuals() -> void:
	if _renderer.unit_mat != null:
		active_anim_config().apply_to_material(_renderer.unit_mat)
	_guides.rebuild_guides()


func step(delta: float) -> void:
	if _view == null:
		return
	var dt := minf(delta, 0.05) * _time_scale
	var cfg := active_anim_config()
	if _renderer.unit_mat != null:
		cfg.apply_to_material(_renderer.unit_mat)

	var mv := _advance_animation(dt, cfg)
	_renderer.flash = maxf(0.0, _renderer.flash - dt * cfg.flash_decay)
	_renderer.dummy_flash = maxf(0.0, _renderer.dummy_flash - dt * 4.5)
	if _renderer.player_cast_pulse > 0.0:
		_renderer.player_cast_pulse = maxf(0.0, _renderer.player_cast_pulse - dt * 2.6)
	_advance_respawn(dt)

	_renderer.vessel_spin_phase = fposmod(
			_renderer.vessel_spin_phase + dt * BattleWorldPresenter.VESSEL_SPIN_SPEED,
			TAU
	)

	_renderer.push_unit_buffers(mv)
	_renderer.push_attached_vessel_buffer()
	_renderer.push_dummy_buffer()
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
			_renderer.phase += dt * 2.0
			_renderer.swing = 0.0
		AnimMode.MOVE:
			var spd := (
					_renderer.monster.move_speed * BattleWorldPresenter.LOGIC_TO_3D_SCALE
					if _renderer.monster != null
					else 2.4
			)
			_renderer.phase += dt * maxf(spd, 0.8) * cfg.move_phase_scale
			_renderer.swing = 0.0
			mv = 1.0
		AnimMode.ATTACK_LOOP:
			_advance_attack_loop(dt, cfg)
		AnimMode.SINGLE_ATTACK:
			_renderer.phase += dt * 2.0
			if _renderer.swing > 0.0:
				_renderer.swing = maxf(0.0, _renderer.swing - dt * cfg.attack_speed)
				_check_impact_crossing(cfg)
		AnimMode.MANUAL_ATTACK:
			_renderer.swing = clampf(1.0 - _manual_u, 0.0, 1.0)
			if absf(_manual_u - cfg.attack_impact_u) <= 0.025 and _renderer.dummy_flash < 0.2:
				_renderer.dummy_flash = 0.65

	return mv


func _advance_attack_loop(dt: float, cfg: UnitAnimConfig) -> void:
	_renderer.phase += dt * 2.2
	if _renderer.swing > 0.0:
		_renderer.swing = maxf(0.0, _renderer.swing - dt * cfg.attack_speed)
		_check_impact_crossing(cfg)
	else:
		_atk_wait -= dt
		if _atk_wait <= 0.0:
			_suppress_impact_cue = false
			_renderer.swing = 1.0
			_prev_u = 0.0
			_atk_wait = 0.50


func _advance_respawn(dt: float) -> void:
	if _renderer.dead_timer > 0.0:
		_renderer.dead_timer = maxf(0.0, _renderer.dead_timer - dt)
		if _renderer.dead_timer <= 0.0:
			_renderer.respawn_pop = 0.15
			if _renderer.unit_mmi != null:
				_renderer.unit_mmi.visible = (
						_renderer.preview_visible
						and (_renderer.unit_mm != null and _renderer.unit_mm.mesh != null)
				)
			if _renderer.vessel_mmi != null:
				_renderer.vessel_mmi.visible = (
						_renderer.preview_visible
						and (_renderer.vessel_mm != null and _renderer.vessel_mm.visible_instance_count > 0)
				)
	elif _renderer.respawn_pop < 1.0:
		_renderer.respawn_pop = minf(1.0, _renderer.respawn_pop + dt / 0.16)
	_advance_dummy_respawn(dt)


func _advance_dummy_respawn(dt: float) -> void:
	if _renderer.dummy_dead_timer > 0.0:
		_renderer.dummy_dead_timer = maxf(0.0, _renderer.dummy_dead_timer - dt)
		if _renderer.dummy_dead_timer <= 0.0:
			_renderer.dummy_respawn_pop = 0.15
			_renderer.refresh_dummy_visibility()
	elif _renderer.dummy_respawn_pop < 1.0:
		_renderer.dummy_respawn_pop = minf(1.0, _renderer.dummy_respawn_pop + dt / 0.16)


func _first_monster_soul_cue_tag() -> String:
	if _renderer.monster == null:
		return ""
	for soul in _renderer.monster.soul_list():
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
	var u := clampf(1.0 - _renderer.swing, 0.0, 1.0)
	if _prev_u < cfg.attack_impact_u and u >= cfg.attack_impact_u:
		_last_impact_triggered = true
		_renderer.dummy_flash = 1.0
		if _renderer.show_dummy and not _suppress_impact_cue:
			var soul_cue := _first_monster_soul_cue_tag()
			if not soul_cue.is_empty() and BattleCuePresets.get_def(soul_cue) != null:
				trigger_cue_demo(soul_cue, false, false)
			else:
				var hit_pos := _renderer.dummy_pos + Vector3(0.0, 0.65, 0.0)
				var is_friend := (
						_renderer.monster != null
						and _renderer.monster.unit_kind == MonsterData.UnitKind.FRIEND
				)
				var col := (
						Color(0.45, 0.95, 1.0, 1.0)
						if is_friend
						else Color(1.0, 0.72, 0.35, 1.0)
				)
				_fx.spawn_sparks(hit_pos, 10, col, 4.2)
	_prev_u = u


func get_view() -> BattleView3D:
	return _view


func get_fx() -> BattleFxPool:
	return _fx


func get_sfx() -> BattleSfxPool:
	return _sfx


func get_mesh_top_height() -> float:
	return _renderer.mesh_top_height()


func get_view_height() -> float:
	if _follow_battle_view:
		return get_battle_view_height()
	return _view_h


func get_time_scale() -> float:
	return _time_scale


func set_preview_visible(visible_on: bool) -> void:
	_renderer.preview_visible = visible_on
	if not visible_on:
		_renderer.dead_timer = 0.0
		_renderer.respawn_pop = 1.0
		_renderer.dummy_dead_timer = 0.0
		_renderer.dummy_respawn_pop = 1.0
	_renderer.refresh_subject_visibility(visible_on)
	_renderer.refresh_dummy_visibility()
	if _guides.guide_mi != null:
		_guides.guide_mi.visible = visible_on and _guides.show_guides
