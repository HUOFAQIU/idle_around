class_name BattleWorldPresenter
extends RefCounted

const INITIAL_BATCH_CAP := 64
const LOGIC_TO_3D_SCALE := 0.095
const DEFAULT_CAST_TINT := Color(1.0, 0.78, 0.36, 1.0)

var shake_mag: float = 0.0
var shake_offset := Vector2.ZERO
var damage_numbers: BattleDamageNumbers = BattleDamageNumbers.new()

var muted: bool:
	get: return _sfx.muted

var _sfx := BattleSfxPool.new()
var _fx := BattleFxPool.new()
var _renderer := BattleUnitBatchRenderer.new()
var _height_fn: Callable = Callable()

var _player_batch_key: String = "player_default"
var _player_visual_scale: float = 1.22
var _player_mesh_top: float = 1.35
var _player_profile: PlayerProfile
var _player_batch_dirty: bool = true
var _player_cast_pulse: float = 0.0
var _pending_lamp_pulse: float = 0.0
var _pending_lamp_tint := DEFAULT_CAST_TINT

func init(owner: Node3D, mat_unit: ShaderMaterial, height_fn: Callable = Callable()) -> void:
	_height_fn = height_fn
	_sfx.init(owner, [], 10)
	_fx.init(owner)
	_renderer.init(owner, mat_unit)
	if not GameFlow.active_character_changed.is_connected(_on_active_character_changed):
		GameFlow.active_character_changed.connect(_on_active_character_changed)
	_sync_player_batch()

func cleanup() -> void:
	if GameFlow != null and GameFlow.active_character_changed.is_connected(_on_active_character_changed):
		GameFlow.active_character_changed.disconnect(_on_active_character_changed)

func clear_fx() -> void:
	_fx.clear()
	shake_mag = 0.0
	shake_offset = Vector2.ZERO
	_player_cast_pulse = 0.0
	_pending_lamp_pulse = 0.0

func reset_visuals(silent: bool) -> void:
	clear_fx()
	if not silent:
		_sfx.play("horn", 0.45)

func toggle_mute() -> void:
	_sfx.toggle_mute()

func play_ui_click() -> void:
	_sfx.play("ui_click", 0.65)

func add_camera_shake(amount: float, cap: float) -> void:
	shake_mag = minf(cap, shake_mag + amount)

func trigger_player_cast_feedback(tint: Color, strength: float = 0.42) -> void:
	var clamped := clampf(strength, 0.18, 0.55)
	_player_cast_pulse = maxf(_player_cast_pulse, clamped)
	_pending_lamp_pulse = maxf(_pending_lamp_pulse, clamped)
	_pending_lamp_tint = tint


func consume_player_lamp_pulse() -> Dictionary:
	if _pending_lamp_pulse <= 0.001:
		return {}
	var res := {
		"strength": _pending_lamp_pulse,
		"tint": _pending_lamp_tint,
	}
	_pending_lamp_pulse = 0.0
	return res


func get_player_cast_origin(battle: BattleManager) -> Vector3:
	var lamp := get_player_lamp_light_state(battle)
	if bool(lamp.get("flame", false)) or bool(lamp.get("light", false)):
		return lamp["pos"] as Vector3
	if battle != null and battle.player != null:
		return logic_to_3d(battle.player.position) + Vector3(0.0, 0.95, 0.0)
	return Vector3(0.0, 0.95, 0.0)


func create_bridge(battle: BattleManager, on_enemy_killed: Callable) -> Battle3DBridge:
	damage_numbers.clear()
	return Battle3DBridge.new(
		battle,
		_fx,
		_sfx,
		logic_to_3d,
		add_camera_shake,
		on_enemy_killed,
		damage_numbers,
		trigger_player_cast_feedback,
		get_player_cast_origin.bind(battle)
	)

func height_at(x: float, z: float) -> float:
	if _height_fn.is_valid():
		return float(_height_fn.call(x, z))
	return 0.0

func logic_to_3d(p: Vector2) -> Vector3:
	var x := p.x * LOGIC_TO_3D_SCALE
	var z := p.y * LOGIC_TO_3D_SCALE
	return Vector3(x, height_at(x, z), z)

func unit_pos_3d(u: BattleUnit) -> Vector3:
	var x := u.position.x * LOGIC_TO_3D_SCALE
	var z := u.position.y * LOGIC_TO_3D_SCALE
	if u.ground_y_dirty:
		u.cached_ground_y = height_at(x, z)
		u.ground_y_dirty = false
	return Vector3(x, u.cached_ground_y, z)

func step_shake(dt: float, elapsed: float) -> void:
	shake_mag = maxf(0.0, shake_mag - dt * 3.2)
	var sh := shake_mag * shake_mag * 0.22
	shake_offset = Vector2(sin(elapsed * 47.0), cos(elapsed * 53.0)) * sh if sh > 1e-5 else Vector2.ZERO

func step_unit_visuals(battle: BattleManager, dt: float, paused: bool) -> void:
	if battle == null:
		return
	for rt in SoulRuntimeDB.player_runtimes():
		rt.refresh_from_ability()
	var p := battle.player
	if p != null and not p.is_dead and not paused:
		p.flash = maxf(0.0, p.flash - dt * 5.0)
		p.swing = 0.0
		p.anim_phase = fposmod(p.anim_phase + dt * 2.8, TAU)
		if _player_cast_pulse > 0.0:
			_player_cast_pulse = maxf(0.0, _player_cast_pulse - dt * 2.6)
	if paused:
		return
	for u in battle.enemies:
		if u == null or u.is_dead:
			continue
		if u.flash > 0.0:
			u.flash = maxf(0.0, u.flash - dt * u.flash_decay)
		if u.swing > 0.0:
			u.swing = maxf(0.0, u.swing - dt * u.attack_anim_speed)
		_step_unit_locomotion_anim(u, dt)
	for u in battle.players:
		if u == null or u == p or not u.is_friend or u.is_dead:
			continue
		if u.flash > 0.0:
			u.flash = maxf(0.0, u.flash - dt * u.flash_decay)
		if u.swing > 0.0:
			u.swing = maxf(0.0, u.swing - dt * u.attack_anim_speed)
		_step_unit_locomotion_anim(u, dt)

func render_frame(battle: BattleManager, dt: float) -> void:
	_renderer.begin_frame()
	if battle != null:
		var p := battle.player
		if p != null and not p.is_dead:
			if _player_batch_dirty:
				_sync_player_batch()
			var cast_mv := (2.0 + _player_cast_pulse * 0.58) if _player_cast_pulse > 0.005 else 0.0
			_renderer.push_unit(_player_batch_key, logic_to_3d(p.position), p.yaw, _player_visual_scale, p.anim_phase, 0.0, p.flash, cast_mv)
		for u in battle.players:
			if u == null or u == p or not u.is_friend or u.is_dead:
				continue
			_render_monster_unit(u)
		for u in battle.enemies:
			if u == null or u.is_dead:
				continue
			_render_monster_unit(u)
	_renderer.flush()

	var projs: Array = battle.projectiles if battle != null else []
	_fx.sync_projectiles(projs, logic_to_3d)
	_fx.step(dt, height_at)
	damage_numbers.step(dt)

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
			"radius": p.body_radius * LOGIC_TO_3D_SCALE,
			"is_player": true,
		})
	for u in battle.enemies:
		if u == null or u.is_dead:
			continue
		entries.append({
			"pos": unit_pos_3d(u),
			"radius": u.body_radius * LOGIC_TO_3D_SCALE,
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

func collect_trample_targets(battle: BattleManager, soldier_dead: bool, soldier_pos: Vector3) -> Array[Vector4]:
	var targets: Array[Vector4] = []
	if not soldier_dead:
		targets.append(Vector4(soldier_pos.x, soldier_pos.y, soldier_pos.z, 1.35))
	if battle == null:
		return targets
	var enemies := battle.enemies
	var en_n := enemies.size()
	var en_step := maxi(1, int(float(en_n) / 63.0))
	var en_i := 0
	while en_i < en_n and targets.size() < 64:
		var u := enemies[en_i]
		if u != null and not u.is_dead:
			var p3 := unit_pos_3d(u)
			targets.append(Vector4(p3.x, p3.y, p3.z, maxf(0.45, u.body_radius * LOGIC_TO_3D_SCALE * 1.15)))
		en_i += en_step
	return targets

func get_player_hp_bar_height() -> float:
	return _player_mesh_top * _player_visual_scale + 0.42

func get_player_lamp_light_state(battle: BattleManager) -> Dictionary:
	if _player_batch_dirty:
		_sync_player_batch()
	var profile := _player_profile
	if profile == null or (not profile.has_coal_lamp_flame and not profile.has_coal_lamp_light):
		return {"flame": false, "light": false, "pos": Vector3.ZERO}
	if battle == null:
		return {"flame": false, "light": false, "pos": Vector3.ZERO}
	var p := battle.player
	if p == null or p.is_dead:
		return {"flame": false, "light": false, "pos": Vector3.ZERO}
	var base_pos := logic_to_3d(p.position)
	var cy := cos(p.yaw)
	var sy := sin(p.yaw)
	var local_off := profile.coal_lamp_local_offset
	var off := Vector3(
		local_off.x * cy + local_off.z * sy,
		local_off.y,
		-local_off.x * sy + local_off.z * cy
	) * _player_visual_scale
	return {"flame": profile.has_coal_lamp_flame, "light": profile.has_coal_lamp_light, "pos": base_pos + off}

func _on_active_character_changed(_character: CharacterDefinition) -> void:
	_player_batch_dirty = true

func _sync_player_batch() -> void:
	_player_batch_dirty = false
	_player_profile = GameFlow.get_player_profile()
	var mesh: Mesh = _player_profile.mesh_3d if _player_profile != null else null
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
	if data != null and data.mesh_3d != null:
		var key := "monster:" + String(data.content_id)
		if not _renderer.has_batch(key):
			_renderer.register_batch(key, data.mesh_3d, INITIAL_BATCH_CAP, data.anim_config)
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
	var x3 := u.position.x * LOGIC_TO_3D_SCALE
	var z3 := u.position.y * LOGIC_TO_3D_SCALE
	if u.ground_y_dirty:
		u.cached_ground_y = height_at(x3, z3)
		u.ground_y_dirty = false
	_renderer.push_unit_fast(
		u.batch_id,
		x3,
		u.cached_ground_y,
		z3,
		u.yaw,
		u.visual_scale,
		u.anim_phase,
		u.swing,
		u.flash,
		u.move_blend
	)
