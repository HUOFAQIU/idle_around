class_name BattleWorldPresenter
extends RefCounted

const INITIAL_BATCH_CAP := 64
const VESSEL_ORBIT_RADIUS: float = 0.82
const VESSEL_HOVER_HEIGHT: float = 0.86
const VESSEL_SPIN_SPEED: float = 0.55

var damage_numbers: BattleDamageNumbers = BattleDamageNumbers.new()

var muted: bool:
	get: return _sfx.muted

var _sfx := BattleSfxPool.new()
var _locomotion_sfx := BattleLocomotionSfx.new()
var _fx := BattleFxPool.new()
var _renderer := BattleUnitBatchRenderer.new()
var _height_fn: Callable = Callable()

var _player_batch_key: String = "player_default"
var _player_visual_scale: float = 1.22
var _player_mesh_top: float = 1.35
var _player_profile: PlayerProfile
var _player_batch_dirty: bool = true
var _player_cast_pulse: float = 0.0
var _vessel_spin_phase: float = 0.0
var _vessel_float_time: float = 0.0
var _vessel_orbit_yaw: float = 0.0
var _vessel_orbit_initialized: bool = false
var _vessel_cast_pulses: Dictionary = {}
var _cached_visual_vessels: Array[SoulVesselData] = []
var _loadout: BattleLoadoutBuilder.Snapshot


func init(owner: Node3D, mat_unit: ShaderMaterial, height_fn: Callable = Callable()) -> void:
	_height_fn = height_fn
	_sfx.init(owner, [], 10)
	_fx.init(owner)
	_renderer.init(owner, mat_unit)
	if not GameFlow.active_character_changed.is_connected(_on_active_character_changed):
		GameFlow.active_character_changed.connect(_on_active_character_changed)
	_sync_player_batch()


func cleanup() -> void:
	if (
			GameFlow != null
			and GameFlow.active_character_changed.is_connected(_on_active_character_changed)
	):
		GameFlow.active_character_changed.disconnect(_on_active_character_changed)


func set_grass_audio_env(grass_enabled: bool, dirt_radius: float) -> void:
	_locomotion_sfx.set_grass_env(grass_enabled, dirt_radius)


func clear_fx() -> void:
	_fx.clear()
	_locomotion_sfx.clear()
	_player_cast_pulse = 0.0
	_vessel_cast_pulses.clear()
	_cached_visual_vessels.clear()
	_loadout = null
	_vessel_orbit_initialized = false


func reset_visuals(silent: bool) -> void:
	clear_fx()
	if not silent:
		_sfx.play("horn", 0.45)


func toggle_mute() -> void:
	_sfx.toggle_mute()


func play_ui_click() -> void:
	_sfx.play("ui_click", 0.65)


func trigger_player_cast_feedback(
		_tint: Color,
		strength: float = 0.42,
		vessel: SoulVesselData = null
) -> void:
	var clamped := clampf(strength, 0.18, 0.55)
	_player_cast_pulse = maxf(_player_cast_pulse, clamped)
	var target_vessel := vessel
	if target_vessel == null:
		var vessels := _cached_visual_vessels
		if not vessels.is_empty():
			target_vessel = vessels[0]
	if target_vessel != null:
		var vid := target_vessel.get_instance_id()
		_vessel_cast_pulses[vid] = maxf(float(_vessel_cast_pulses.get(vid, 0.0)), clamped)


func get_player_cast_origin(battle: BattleManager, vessel: SoulVesselData = null) -> Vector3:
	if battle != null and battle.player != null:
		var vessels := _cached_visual_vessels
		if not vessels.is_empty():
			var idx: int = 0
			if vessel != null:
				var found := vessels.find(vessel)
				if found >= 0:
					idx = found
			var target_vessel := vessels[idx]
			var p := battle.player
			var base_pos := logic_to_3d(p.position)
			var v_pos := _vessel_slot_pos(p, base_pos, idx, vessels.size())
			var raw_scale := float(_loadout.scales.get(target_vessel, 1.0)) if _loadout != null else 1.0
			var v_scale := clampf(raw_scale, 0.2, 3.0)
			return v_pos + Vector3(0.0, 0.30 * v_scale * _player_visual_scale, 0.0)
		return logic_to_3d(battle.player.position) + Vector3(0.0, 0.95, 0.0)
	return Vector3(0.0, 0.95, 0.0)


func create_bridge(
		battle: BattleManager,
		on_enemy_killed: Callable,
		on_weather_changed: Callable = Callable()
) -> Battle3DBridge:
	damage_numbers.clear()
	var callbacks := Battle3DBridge.Callbacks.new()
	callbacks.to_3d = logic_to_3d
	callbacks.on_enemy_killed = on_enemy_killed
	callbacks.on_player_cast = trigger_player_cast_feedback
	callbacks.get_cast_origin = func(vessel: SoulVesselData = null) -> Vector3:
		return get_player_cast_origin(battle, vessel)
	callbacks.on_weather_changed = on_weather_changed
	return Battle3DBridge.new(battle, _fx, _sfx, callbacks, damage_numbers)


func height_at(x: float, z: float) -> float:
	if _height_fn.is_valid():
		return float(_height_fn.call(x, z))
	return 0.0


func logic_to_3d(p: Vector2) -> Vector3:
	var x := p.x * BattleSpace.LOGIC_TO_3D_SCALE
	var z := p.y * BattleSpace.LOGIC_TO_3D_SCALE
	return Vector3(x, height_at(x, z), z)


func unit_pos_3d(u: BattleUnit) -> Vector3:
	var x := u.position.x * BattleSpace.LOGIC_TO_3D_SCALE
	var z := u.position.y * BattleSpace.LOGIC_TO_3D_SCALE
	if u.ground_y_dirty:
		u.cached_ground_y = height_at(x, z)
		u.ground_y_dirty = false
	return Vector3(x, u.cached_ground_y, z)


func pick_enemy_at_ray(
		battle: BattleManager,
		ray_origin: Vector3,
		ray_dir: Vector3
) -> BattleUnit:
	if battle == null or ray_dir.length_squared() <= 0.0001:
		return null
	var dir := ray_dir.normalized()
	var best: BattleUnit = null
	var best_t: float = INF
	for u in battle.enemies:
		if u == null or u.is_dead:
			continue
		var t := _ray_hit_unit(u, ray_origin, dir)
		if t >= 0.0 and t < best_t:
			best_t = t
			best = u
	return best


func _ray_hit_unit(u: BattleUnit, ray_origin: Vector3, ray_dir: Vector3) -> float:
	var pos := unit_pos_3d(u)
	var center := pos + Vector3(0.0, maxf(u.hit_height * 0.5, 0.35), 0.0)
	var radius := maxf(
			u.body_radius * BattleSpace.LOGIC_TO_3D_SCALE * 1.15,
			maxf(u.hit_height * 0.52, 0.45)
	)
	var oc := ray_origin - center
	var b := oc.dot(ray_dir)
	var c := oc.dot(oc) - radius * radius
	var disc := b * b - c
	if disc < 0.0:
		return -1.0
	var sqrt_d := sqrt(disc)
	var t := -b - sqrt_d
	if t < 0.0:
		t = -b + sqrt_d
	return t if t >= 0.0 else -1.0


func step_unit_visuals(battle: BattleManager, dt: float, paused: bool) -> void:
	if battle == null:
		return
	for rt in SoulRuntimeDB.player_runtimes():
		rt.refresh_from_ability()
	var p := battle.player
	if p != null and not p.is_dead and not paused:
		_step_player_visuals(p, dt)
	if paused:
		return
	_step_enemy_visuals(battle, dt)
	_step_friend_visuals(battle, p, dt)
	_locomotion_sfx.step(battle, _sfx)


func _step_player_visuals(p: BattleUnit, dt: float) -> void:
	p.flash = maxf(0.0, p.flash - dt * 5.0)
	p.swing = 0.0
	p.anim_phase = fposmod(p.anim_phase + dt * 2.8, TAU)
	_vessel_spin_phase = fposmod(_vessel_spin_phase + dt * VESSEL_SPIN_SPEED, TAU)
	_vessel_float_time += dt * 2.2
	if not _vessel_orbit_initialized:
		_vessel_orbit_yaw = p.yaw
		_vessel_orbit_initialized = true
	else:
		_vessel_orbit_yaw = lerp_angle(_vessel_orbit_yaw, p.yaw, 1.0 - exp(-dt * 4.5))
	if _player_cast_pulse > 0.0:
		_player_cast_pulse = maxf(0.0, _player_cast_pulse - dt * 2.6)
	if not _vessel_cast_pulses.is_empty():
		var done_ids: Array[int] = []
		for vid in _vessel_cast_pulses.keys():
			var next_v := maxf(0.0, float(_vessel_cast_pulses[vid]) - dt * 2.8)
			if next_v <= 0.001:
				done_ids.append(int(vid))
			else:
				_vessel_cast_pulses[vid] = next_v
		for vid in done_ids:
			_vessel_cast_pulses.erase(vid)


func _step_actor_visuals(u: BattleUnit, dt: float) -> void:
	if u.flash > 0.0:
		u.flash = maxf(0.0, u.flash - dt * u.flash_decay)
	if u.swing > 0.0:
		u.swing = maxf(0.0, u.swing - dt * u.attack_anim_speed)
	_step_unit_locomotion_anim(u, dt)


func _step_enemy_visuals(battle: BattleManager, dt: float) -> void:
	for u in battle.enemies:
		if u == null or u.is_dead:
			continue
		_step_actor_visuals(u, dt)


func _step_friend_visuals(battle: BattleManager, p: BattleUnit, dt: float) -> void:
	for u in battle.players:
		if u == null or u == p or not u.is_friend or u.is_dead:
			continue
		_step_actor_visuals(u, dt)


func render_frame(battle: BattleManager, dt: float, paused: bool = false) -> void:
	_renderer.begin_frame()
	if battle != null:
		var p := battle.player
		if p != null and not p.is_dead:
			_render_player(p)
		_render_friends(battle, p)
		for u in battle.enemies:
			if u == null or u.is_dead:
				continue
			_render_monster_unit(u)
	_renderer.flush()

	var projs: Array[SoulProjectile] = []
	if battle != null:
		projs = battle.projectiles
	_fx.sync_projectiles(projs, logic_to_3d)
	if not paused:
		_fx.step(dt, height_at)
		damage_numbers.step(dt)


func _render_player(p: BattleUnit) -> void:
	if _player_batch_dirty:
		_sync_player_batch()
	var player_pos := logic_to_3d(p.position)
	var cast_mv := (2.0 + _player_cast_pulse * 0.58) if _player_cast_pulse > 0.005 else 0.0
	_renderer.push_unit(
			_player_batch_key,
			player_pos,
			p.yaw,
			_player_visual_scale,
			Vector4(p.anim_phase, 0.0, p.flash, cast_mv)
	)
	_render_equipped_vessels(p, player_pos)


func _render_friends(battle: BattleManager, p: BattleUnit) -> void:
	for u in battle.players:
		if u == null or u == p or not u.is_friend or u.is_dead:
			continue
		_render_monster_unit(u)


func get_gpu_unit_count() -> int:
	return _renderer.get_total_visible_units()


func get_collider_entries(battle: BattleManager) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if battle == null:
		return entries
	var p := battle.player
	if p != null and not p.is_dead:
		entries.append({
			"pos": logic_to_3d(p.position),
			"radius": p.body_radius * BattleSpace.LOGIC_TO_3D_SCALE,
			"is_player": true,
		})
	for u in battle.enemies:
		if u == null or u.is_dead:
			continue
		entries.append({
			"pos": unit_pos_3d(u),
			"radius": u.body_radius * BattleSpace.LOGIC_TO_3D_SCALE,
			"is_player": false,
		})
	return entries


func get_hp_bar_entries(battle: BattleManager) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if battle == null:
		return entries
	for unit in battle.enemies:
		if unit == null or unit.is_dead or unit.health_attr == null or unit.max_health_attr == null:
			continue
		var hp := unit.health_attr.current_value
		var mhp := unit.max_health_attr.current_value
		if hp >= mhp - 0.01:
			continue
		entries.append({
			"pos": unit_pos_3d(unit) + Vector3(0.0, unit.hit_height + 0.45, 0.0),
			"hp": hp,
			"max_hp": mhp,
		})
	return entries


func collect_trample_targets(
		battle: BattleManager,
		soldier_dead: bool,
		soldier_pos: Vector3
) -> Array[Vector4]:
	var targets: Array[Vector4] = []
	if not soldier_dead:
		targets.append(Vector4(soldier_pos.x, soldier_pos.y, soldier_pos.z, 1.35))
	if battle == null:
		return targets
	var enemies := battle.enemies
	var en_n := enemies.size()
	var en_step := maxi(1, int(float(en_n) / 63.0))
	var en_i: int = 0
	while en_i < en_n and targets.size() < 64:
		var u := enemies[en_i]
		if u != null and not u.is_dead:
			var p3 := unit_pos_3d(u)
			var radius := maxf(0.45, u.body_radius * BattleSpace.LOGIC_TO_3D_SCALE * 1.15)
			targets.append(Vector4(p3.x, p3.y, p3.z, radius))
		en_i += en_step
	return targets


func get_player_hp_bar_height() -> float:
	return _player_mesh_top * _player_visual_scale + 0.42


func _on_active_character_changed(_character: CharacterDefinition) -> void:
	_player_batch_dirty = true


func _sync_player_batch() -> void:
	_player_batch_dirty = false
	_player_profile = GameFlow.get_player_profile()
	var mesh: Mesh = _player_profile.resolve_mesh_3d() if _player_profile != null else null
	_player_visual_scale = _player_profile.visual_scale if _player_profile != null else 1.18
	if mesh == null:
		mesh = load("res://windows/Battle/assets/models/footman_s.res") as Mesh
		_player_visual_scale = 1.18
	_player_mesh_top = maxf(mesh.get_aabb().end.y, 1.0) if mesh != null else 1.35
	var key := "player:%s" % (mesh.resource_path if mesh != null and not mesh.resource_path.is_empty() else "default")
	_player_batch_key = key
	if mesh != null and not _renderer.has_batch(key):
		_renderer.register_batch(key, mesh, 2)


func _ensure_monster_batch(data: MonsterData) -> String:
	var mesh := data.resolve_mesh_3d() if data != null else null
	if mesh != null:
		var key := "monster:" + String(data.content_id)
		if not _renderer.has_batch(key):
			_renderer.register_batch(key, mesh, INITIAL_BATCH_CAP, data.anim_config)
		return key
	return ""


func _step_unit_locomotion_anim(u: BattleUnit, dt: float) -> void:
	if u.is_moving:
		u.anim_state = BattleUnit.AnimState.MOVE
		u.move_blend = minf(1.0, u.move_blend + dt * 7.0)
		return
	if u.anim_state == BattleUnit.AnimState.MOVE:
		u.anim_state = BattleUnit.AnimState.LANDING if u.hop_move_sync else BattleUnit.AnimState.IDLE
	if u.anim_state == BattleUnit.AnimState.LANDING:
		var mod_phase := fposmod(u.anim_phase, TAU)
		if mod_phase <= 0.04 or mod_phase >= TAU - 0.04:
			u.anim_phase = 0.0
			u.anim_state = BattleUnit.AnimState.IDLE
		else:
			var step_rate := maxf(u.move_speed, 8.0) * 0.28 * u.move_phase_scale
			var next_phase := mod_phase + dt * step_rate
			if next_phase >= TAU:
				u.anim_phase = 0.0
				u.anim_state = BattleUnit.AnimState.IDLE
			else:
				u.anim_phase = next_phase
				u.move_blend = 1.0
				return
	if u.move_blend > 0.0:
		u.move_blend = maxf(0.0, u.move_blend - dt * 5.5)
		if not u.hop_move_sync:
			u.anim_phase = fposmod(u.anim_phase + dt * 3.0, TAU)
	else:
		u.anim_phase = fposmod(u.anim_phase + dt * 3.0, TAU)


func _render_monster_unit(u: BattleUnit) -> void:
	if u.batch_id < 0:
		if u.batch_key.is_empty():
			u.batch_key = _ensure_monster_batch(u.monster_data)
		if u.batch_key.is_empty():
			return
		u.batch_id = _renderer.get_batch_id(u.batch_key)
		if u.batch_id < 0:
			return
	var x3 := u.position.x * BattleSpace.LOGIC_TO_3D_SCALE
	var z3 := u.position.y * BattleSpace.LOGIC_TO_3D_SCALE
	if u.ground_y_dirty:
		u.cached_ground_y = height_at(x3, z3)
		u.ground_y_dirty = false
	_renderer.push_unit_fast(
			u.batch_id,
			Vector3(x3, u.cached_ground_y, z3),
			u.yaw,
			u.visual_scale,
			Vector4(u.anim_phase, u.swing, u.flash, u.move_blend)
	)


func bind_loadout(loadout: BattleLoadoutBuilder.Snapshot) -> void:
	clear_fx()
	_loadout = loadout
	if loadout == null:
		return
	for vessel in loadout.vessels:
		if loadout.meshes.get(vessel) != null:
			_cached_visual_vessels.append(vessel)


func _vessel_slot_pos(player: BattleUnit, player_pos: Vector3, idx: int, count: int) -> Vector3:
	var hover_y := VESSEL_HOVER_HEIGHT * _player_visual_scale
	var orbit_r := VESSEL_ORBIT_RADIUS * _player_visual_scale
	var rel_ang: float = -1.18
	if count > 1:
		var frac := float(idx) / float(count - 1)
		rel_ang = lerpf(-1.45, 1.45, frac)
	var base_yaw := _vessel_orbit_yaw if _vessel_orbit_initialized else player.yaw
	var world_ang := base_yaw + PI + rel_ang
	return player_pos + Vector3(
			sin(world_ang) * orbit_r,
			hover_y,
			cos(world_ang) * orbit_r
	)


func _render_equipped_vessels(player: BattleUnit, player_pos: Vector3) -> void:
	var vessels := _cached_visual_vessels
	var count := vessels.size()
	if count == 0:
		return
	for i in count:
		var vessel := vessels[i]
		var key := _ensure_vessel_batch(vessel)
		if key.is_empty():
			continue
		var v_pos := _vessel_slot_pos(player, player_pos, i, count)
		var phase := _vessel_float_time + float(i) * 2.1
		var base_yaw := _vessel_orbit_yaw if _vessel_orbit_initialized else player.yaw
		var v_yaw := fposmod(base_yaw + _vessel_spin_phase + float(i) * 0.7, TAU)
		var v_pulse := float(_vessel_cast_pulses.get(vessel.get_instance_id(), 0.0))
		var pulse_scale := 1.0 + v_pulse * 0.16
		var sc := clampf(_loadout.scales[vessel], 0.2, 3.0) * _player_visual_scale * pulse_scale
		_renderer.push_unit(key, v_pos, v_yaw, sc, Vector4(phase, 0.0, v_pulse, 0.0))


func _ensure_vessel_batch(vessel: SoulVesselData) -> String:
	var mesh := _loadout.meshes[vessel]
	if mesh == null:
		return ""
	var path := mesh.resource_path
	var key := "vessel:%s" % (path if not path.is_empty() else str(mesh.get_instance_id()))
	if not _renderer.has_batch(key):
		_renderer.register_batch(key, mesh, 8)
	return key
