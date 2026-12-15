class_name CrowdMotionSolver
extends RefCounted

const MOVE_BUDGET_PER_FRAME: int = 200
const FRONT_BLOCK_DAMP: float = 0.72
const MOVE_EVENT_STEP_DIST: float = 16.0
const MOVE_RESUME_HYSTERESIS: float = 4.0
const PUSH_APPLY_RATE: float = 12.0
const ORBIT_SPEED_RATIO: float = 0.65
const HOLD_RETREAT_RATIO: float = 0.65
const HOLD_RETREAT_SPEED_RATIO: float = 0.75

const FRIEND_GUARD_RADIUS: float = 120.0
const FRIEND_FOLLOW_DIST: float = 28.0

var _move_slice: int = 0


func reset() -> void:
	_move_slice = 0


func step_enemies(
		battle: BattleManager,
		enemies: Array[BattleUnit],
		player: BattleUnit,
		spatial: UnitSpatialIndex,
		delta: float
) -> void:
	if player == null or player.is_dead:
		return
	spatial.rebuild_grid()
	var slices := maxi(
			1,
			int(ceil(float(enemies.size()) / float(MOVE_BUDGET_PER_FRAME)))
	)
	_move_slice = (_move_slice + 1) % slices
	var player_pos := player.position
	var player_r := player.body_radius
	for idx in enemies.size():
		var unit := enemies[idx]
		if unit == null or unit.is_dead:
			continue
		var run_heavy := slices == 1 or (idx % slices == _move_slice)
		if run_heavy:
			_update_enemy_steering(battle, unit, player, player_pos, spatial)
		_integrate_enemy_motion(battle, unit, delta, player_pos, player_r)


func _update_enemy_steering(
		battle: BattleManager,
		unit: BattleUnit,
		player: BattleUnit,
		player_pos: Vector2,
		spatial: UnitSpatialIndex
) -> void:
	if unit.brain == null:
		return
	var distance := player_pos.distance_to(unit.position)
	var engage_dist := unit.engage_distance_to(player)
	var in_range := distance <= engage_dist
	var max_push := maxf(unit.body_radius * 0.85, 5.5)
	var raw_push := spatial.compute_push_displacement(
			unit,
			Vector2i(10, 24),
			max_push,
			player_pos,
			true
	)
	unit.cached_sep = unit.cached_sep.lerp(raw_push, 0.65)
	if in_range:
		if not unit.brain.is_physics_processing():
			unit.ensure_soul_abilities_loaded()
			if not unit.brain.abilities.is_empty():
				unit.brain.set_physics_process(true)
				unit.sync_asc_processing()
			if CombatTelemetry.is_unit_detailed(unit):
				battle.events.emit_event(BattleEvent.CATEGORY_BATTLE, "enemy_in_range", {
					"actor_unit": unit,
					"distance": distance,
				}, BattleEvent.IMPORTANCE_DETAIL)
	else:
		if unit.brain.is_physics_processing():
			unit.brain.set_physics_process(false)
			unit.sync_asc_processing()
			if CombatTelemetry.is_unit_detailed(unit):
				battle.events.emit_event(BattleEvent.CATEGORY_BATTLE, "enemy_out_of_range", {
					"actor_unit": unit,
					"distance": distance,
				}, BattleEvent.IMPORTANCE_DETAIL)


func _integrate_enemy_motion(
		battle: BattleManager,
		unit: BattleUnit,
		delta: float,
		player_pos: Vector2,
		player_r: float
) -> void:
	if unit.brain == null:
		return
	var spatial := battle.spatial
	var to_player := player_pos - unit.position
	var distance := _face_player(unit, to_player)
	var engage_dist := _enemy_engage_distance(unit, battle, player_r)
	var stop_threshold := engage_dist if unit.is_moving else engage_dist + MOVE_RESUME_HYSTERESIS
	var push_scale := clampf(delta * PUSH_APPLY_RATE, 0.0, 1.0)
	if unit.is_unit_frozen():
		unit.velocity = Vector2.ZERO
		unit.is_moving = false
		return
	var hop_mod := fposmod(unit.anim_phase, TAU) if unit.hop_move_sync else 0.0
	var finishing_hop := _finishing_hop(unit, distance, stop_threshold, hop_mod)
	if distance <= stop_threshold and not finishing_hop:
		_integrate_in_range_motion(
				battle, unit, delta, player_pos, player_r, to_player,
				distance, engage_dist, push_scale, spatial
		)
		return

	if distance <= 0.001:
		return
	var speed := unit.get_move_speed()
	var dir := to_player / distance
	var min_player_dist := unit.body_radius + player_r
	var stop_dist := min_player_dist if unit.hop_move_sync else maxf(
			min_player_dist,
			engage_dist - 1.5
	)
	var eff_speed := _hop_speed(unit, speed)
	var phase_step := delta * speed * 0.28 * unit.move_phase_scale
	var step_dt := delta
	var landed_now := _lands_this_step(finishing_hop, phase_step, hop_mod)
	if landed_now:
		step_dt = delta * clampf((TAU - hop_mod) / phase_step, 0.0, 1.0)
	var opp_push := maxf(-unit.cached_sep.dot(dir), 0.0)
	var front_block := clampf(opp_push / maxf(unit.body_radius * 0.45, 2.0), 0.0, 1.0)
	var step_dist := minf(
			eff_speed * step_dt * (1.0 - front_block * FRONT_BLOCK_DAMP),
			maxf(distance - stop_dist, 0.0)
	)
	unit.position += dir * step_dist + unit.cached_sep * push_scale
	_clamp_unit_outside_player(unit, player_pos, min_player_dist, -dir)
	unit.ground_y_dirty = true
	_apply_motion_phase(unit, dir, speed, phase_step, landed_now)
	spatial.update(unit)
	_emit_move_if_crossed(battle, unit)


func _face_player(unit: BattleUnit, to_player: Vector2) -> float:
	var d2 := to_player.length_squared()
	var distance := sqrt(d2) if d2 > 0.0001 else 0.0
	if distance > 0.001:
		unit.yaw = atan2(to_player.x, to_player.y)
	return distance


func _lands_this_step(finishing: bool, step: float, phase: float) -> bool:
	return finishing and step > 0.0001 and phase + step >= TAU


func _hop_speed(unit: BattleUnit, speed: float) -> float:
	var eff_speed := speed
	if unit.hop_move_sync:
		var hop_factor := (
				unit.anim_config.sample_hop(unit.anim_phase)
				if unit.anim_config != null
				else absf(sin(unit.anim_phase * 0.5))
		)
		eff_speed = speed * (0.15 + 1.35 * hop_factor)
	return eff_speed


func _apply_motion_phase(
		unit: BattleUnit,
		dir: Vector2,
		speed: float,
		phase_step: float,
		landed_now: bool
) -> void:
	if landed_now:
		unit.anim_phase = 0.0
		unit.velocity = Vector2.ZERO
		unit.is_moving = false
	else:
		unit.velocity = dir * speed
		unit.is_moving = true
		unit.anim_phase += phase_step


func _enemy_engage_distance(unit: BattleUnit, battle: BattleManager, player_r: float) -> float:
	return (
			unit.engage_distance_to(battle.player)
			if battle.player != null
			else (unit.body_radius + player_r + 1.5)
	)


func _finishing_hop(
		unit: BattleUnit,
		distance: float,
		stop_threshold: float,
		hop_mod: float
) -> bool:
	return (
			distance <= stop_threshold
			and unit.is_moving
			and unit.hop_move_sync
			and hop_mod > 0.08
			and hop_mod < TAU - 0.08
	)


func _integrate_in_range_motion(
		battle: BattleManager,
		unit: BattleUnit,
		delta: float,
		player_pos: Vector2,
		player_r: float,
		to_player: Vector2,
		distance: float,
		engage_dist: float,
		push_scale: float,
		spatial: UnitSpatialIndex
) -> void:
	var min_player_dist := unit.body_radius + player_r
	var fallback := -to_player / distance if distance > 0.001 else Vector2.RIGHT
	var style := unit.movement_style
	if style == MonsterData.MovementStyle.ORBIT and distance > 0.001:
		var speed := unit.get_move_speed() * ORBIT_SPEED_RATIO
		var sign_dir := 1.0 if (unit.get_instance_id() & 1) == 0 else -1.0
		var tangent := Vector2(-to_player.y, to_player.x) / distance * sign_dir
		unit.velocity = tangent * speed
		unit.position += tangent * speed * delta + unit.cached_sep * push_scale
		_clamp_unit_outside_player(unit, player_pos, min_player_dist, fallback)
		unit.ground_y_dirty = true
		unit.is_moving = speed > 0.001
		unit.anim_phase += delta * speed * 0.28 * unit.move_phase_scale
		spatial.update(unit)
		_emit_move_if_crossed(battle, unit)
		return
	if (
			style == MonsterData.MovementStyle.HOLD_RANGE
			and unit.engage_ring > 1
			and distance < engage_dist * HOLD_RETREAT_RATIO
	):
		var speed := unit.get_move_speed() * HOLD_RETREAT_SPEED_RATIO
		unit.velocity = fallback * speed
		unit.position += fallback * speed * delta + unit.cached_sep * push_scale
		_clamp_unit_outside_player(unit, player_pos, min_player_dist, fallback)
		unit.ground_y_dirty = true
		unit.is_moving = speed > 0.001
		unit.anim_phase += delta * speed * 0.28 * unit.move_phase_scale
		spatial.update(unit)
		_emit_move_if_crossed(battle, unit)
		return
	unit.velocity = Vector2.ZERO
	unit.is_moving = false
	if unit.cached_sep.length_squared() > 0.0025:
		unit.position += unit.cached_sep * push_scale
		_clamp_unit_outside_player(unit, player_pos, min_player_dist, fallback)
		unit.ground_y_dirty = true
		spatial.update(unit)


func _emit_move_if_crossed(battle: BattleManager, unit: BattleUnit) -> void:
	if (
			unit.position.distance_squared_to(unit.move_trigger_anchor)
			< MOVE_EVENT_STEP_DIST * MOVE_EVENT_STEP_DIST
	):
		return
	var from_pos := unit.move_trigger_anchor
	unit.move_trigger_anchor = unit.position
	if not battle.trigger_listeners(GameplayTags.Event_Movement_UnitMoved).is_empty():
		unit.moved.emit(unit, from_pos, unit.position)
	if (
			CombatTelemetry.record_detail_globally
			or CombatTelemetry.watch_unit_id == unit.get_instance_id()
	):
		battle.events.emit_event(BattleEvent.CATEGORY_BATTLE, "moved", {
			"actor_unit": unit,
			"from": [from_pos.x, from_pos.y],
			"to": [unit.position.x, unit.position.y],
		}, BattleEvent.IMPORTANCE_DETAIL)


func _clamp_unit_outside_player(
		unit: BattleUnit,
		player_pos: Vector2,
		min_dist: float,
		fallback_dir: Vector2
) -> void:
	var after := unit.position - player_pos
	var after_d2 := after.length_squared()
	if after_d2 < min_dist * min_dist:
		var push_dir := after / sqrt(after_d2) if after_d2 > 0.0001 else fallback_dir
		unit.position = player_pos + push_dir * min_dist


func step_friends(
		battle: BattleManager,
		player: BattleUnit,
		delta: float
) -> void:
	if player == null or player.is_dead:
		return
	var player_pos := player.position
	var spatial := battle.spatial
	var enemies := battle.registry.enemies
	for unit in battle.registry.players:
		if unit == null or unit == player or not unit.is_friend or unit.is_dead:
			continue
		var target := _pick_friend_target(unit, enemies, player_pos)
		unit.ai_target = target
		if unit.attack_ai == MonsterData.AttackAI.SUPPORT_PLAYER:
			_enable_support_brain(unit)
			_follow_anchor(battle, unit, player_pos, delta, spatial)
			continue
		if target == null:
			_pause_friend_brain(unit)
			_follow_anchor(battle, unit, player_pos, delta, spatial)
			continue
		_update_enemy_steering(battle, unit, target, target.position, spatial)
		_integrate_enemy_motion(battle, unit, delta, target.position, target.body_radius)


func _enable_support_brain(unit: BattleUnit) -> void:
	if unit.brain != null and not unit.brain.is_physics_processing():
		unit.ensure_soul_abilities_loaded()
		if not unit.brain.abilities.is_empty():
			unit.brain.set_physics_process(true)
			unit.sync_asc_processing()


func _pause_friend_brain(unit: BattleUnit) -> void:
	if unit.brain != null and unit.brain.is_physics_processing():
		unit.brain.set_physics_process(false)
		unit.sync_asc_processing()


func _prefer_lower_hp(
		unit: BattleUnit, best: BattleUnit, hp_pct: float, best_score: float, d2: float
) -> bool:
	if best == null or hp_pct < best_score - 0.001:
		return true
	if absf(hp_pct - best_score) <= 0.001:
		return d2 < unit.position.distance_squared_to(best.position)
	return false


func _prefer_higher_tier(
		best: BattleUnit, e: BattleUnit, best_tier: int, d2: float, best_score: float
) -> bool:
	return best == null or e.tier > best_tier or (e.tier == best_tier and d2 < best_score)


func _pick_friend_target(
		unit: BattleUnit,
		enemies: Array[BattleUnit],
		player_pos: Vector2
) -> BattleUnit:
	if unit.attack_ai == MonsterData.AttackAI.SUPPORT_PLAYER:
		return null
	var best: BattleUnit = null
	var best_score: float = INF
	var best_tier: int = -1
	var guard_r2 := FRIEND_GUARD_RADIUS * FRIEND_GUARD_RADIUS
	for e in enemies:
		if not _eligible_friend_target(unit, e, player_pos, guard_r2):
			continue
		var d2 := unit.position.distance_squared_to(e.position)
		match unit.attack_ai:
			MonsterData.AttackAI.LOWEST_HP:
				var hp_pct := e.health_percent()
				if _prefer_lower_hp(unit, best, hp_pct, best_score, d2):
					best = e
					best_score = hp_pct
			MonsterData.AttackAI.HIGHEST_TIER:
				if _prefer_higher_tier(best, e, best_tier, d2, best_score):
					best = e
					best_tier = e.tier
					best_score = d2
			_:
				if d2 < best_score:
					best = e
					best_score = d2
	return best


func _eligible_friend_target(
		unit: BattleUnit,
		e: BattleUnit,
		player_pos: Vector2,
		guard_r2: float
) -> bool:
	if e == null or e.is_dead:
		return false
	if unit.attack_ai == MonsterData.AttackAI.GUARD_PLAYER:
		if player_pos.distance_squared_to(e.position) > guard_r2:
			return false
	return true


func _follow_anchor(
		battle: BattleManager,
		unit: BattleUnit,
		anchor: Vector2,
		delta: float,
		spatial: UnitSpatialIndex
) -> void:
	if unit.is_unit_frozen():
		unit.velocity = Vector2.ZERO
		unit.is_moving = false
		return
	var to_anchor := anchor - unit.position
	var dist := to_anchor.length()
	if dist <= FRIEND_FOLLOW_DIST:
		unit.velocity = Vector2.ZERO
		unit.is_moving = false
		return
	var dir := to_anchor / dist
	unit.yaw = atan2(dir.x, dir.y)
	var speed := unit.get_move_speed()
	var step_dist := minf(speed * delta, dist - FRIEND_FOLLOW_DIST)
	unit.velocity = dir * speed
	unit.position += dir * step_dist
	unit.ground_y_dirty = true
	unit.is_moving = true
	unit.anim_phase += delta * speed * 0.28 * unit.move_phase_scale
	spatial.update(unit)
	_emit_move_if_crossed(battle, unit)
