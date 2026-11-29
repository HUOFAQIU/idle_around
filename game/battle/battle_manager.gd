class_name BattleManager extends Node

const MOVE_BUDGET_PER_FRAME : int = 200
const TICK_END_PHYSICS_PRIORITY : int = 128
const FRONT_BLOCK_DAMP: float = 0.72
const MOVE_EVENT_STEP_DIST: float = 16.0
const MOVE_RESUME_HYSTERESIS : float = 4.0

var spawn_enemy: Callable = Callable()
var recycle_enemy: Callable = Callable()
var loot_sink: Callable = Callable()
var loot_rarity: int = SoulEmotion.DEFAULT_RARITY
var player: BattleUnit
var is_running: bool = false

var events: BattleEventBus = BattleEventBus.new()

var clock: BattleClock

var rng := RandomNumberGenerator.new()

var registry: UnitRegistry = UnitRegistry.new()
var spatial: UnitSpatialIndex = UnitSpatialIndex.new()

var units: Array[BattleUnit]:
	get:
		return registry.units
var players: Array[BattleUnit]:
	get:
		return registry.players
var enemies: Array[BattleUnit]:
	get:
		return registry.enemies

var _loot: LootRoller
var _tick_count: int = 0
var _move_slice: int = 0
var _trigger_listeners: Dictionary = {}
var _dirty_brains: Array[BattleBrain] = []
var projectiles: Array[SoulProjectile] = []


func setup() -> void:
	process_physics_priority = TICK_END_PHYSICS_PRIORITY
	_tick_count = 0
	_dirty_brains.clear()
	projectiles.clear()
	clock = BattleClock.new()
	clock.name = "BattleClock"
	add_child(clock)
	_loot = LootRoller.new(events, loot_sink)


func add_unit(unit: BattleUnit) -> void:
	registry.add(unit)
	unit.move_trigger_anchor = unit.position
	spatial.register(unit)
	events.emit_event(BattleEvent.CATEGORY_BATTLE, "unit_added", {
		"actor_unit": unit,
		"pos": [unit.position.x, unit.position.y],
		"souls": unit.loadout.map(func(runtime): return runtime.display_name() if runtime != null else ""),
	}, BattleEvent.IMPORTANCE_DETAIL)

	if not unit.died.is_connected(_on_unit_died):
		unit.died.connect(_on_unit_died)
	if not unit.moved.is_connected(_on_unit_moved):
		unit.moved.connect(_on_unit_moved)
	if is_running:
		unit.brain.begin_charge()
	if unit.team == BattleUnit.Team.ENEMY and unit.brain != null:
		unit.brain.set_physics_process(false)
	if clock != null and unit.asc != null:
		unit.asc.manual_time = clock.manual


func _on_unit_moved(unit: BattleUnit, from_cell: Vector2i, to_cell: Vector2i) -> void:
	for listener in trigger_listeners(GameplayTags.Event_Movement_UnitMoved):
		listener.on_enemy_moved(unit, from_cell, to_cell)


func set_trigger_listener(unit: BattleUnit, event_tag: StringName, enabled: bool) -> void:
	var listeners: Array = _trigger_listeners.get(event_tag, [])
	var index := listeners.find(unit)
	if enabled and index == -1:
		listeners.append(unit)
	elif not enabled and index >= 0:
		listeners.remove_at(index)
	_trigger_listeners[event_tag] = listeners


func trigger_listeners(event_tag: StringName) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	var listeners: Array = _trigger_listeners.get(event_tag, [])
	for item in listeners:
		var unit := item as BattleUnit
		if unit != null and is_instance_valid(unit) and not unit.is_dead:
			result.append(unit)
	return result


func begin() -> void:
	is_running = true
	_tick_count = 0

	for unit in units:
		unit.brain.begin_charge()


func _physics_process(delta: float) -> void:
	if clock != null and clock.manual:
		return
	advance_projectiles(delta)
	advance(delta)


func add_projectile(projectile: SoulProjectile) -> void:
	if projectile != null:
		projectiles.append(projectile)


func advance_projectiles(delta: float) -> void:
	if projectiles.is_empty():
		return
	var active := projectiles.duplicate()
	for projectile in active:
		if projectile != null and projectile.is_active():
			projectile.advance(delta)
	var keep: Array[SoulProjectile] = []
	for projectile in projectiles:
		if projectile != null and projectile.is_active():
			keep.append(projectile)
	projectiles = keep


func advance(delta: float) -> void:
	if not is_running or player == null or player.is_dead:
		return
	var slices := maxi(
		1,
		int(ceil(float(registry.enemies.size()) / float(MOVE_BUDGET_PER_FRAME)))
	)
	_move_slice = (_move_slice + 1) % slices
	var player_pos := player.position
	var player_r := player.body_radius
	for unit in registry.enemies:
		if unit == null or unit.is_dead:
			continue
		var run_heavy := slices == 1 or (unit.get_instance_id() % slices == _move_slice)
		if run_heavy:
			_update_enemy_steering(unit, player_pos)
		_integrate_enemy_motion(unit, delta, player_pos, player_r)

	_tick_count += 1
	_flush_brain_activations()


func advance_units(delta: float) -> void:
	for unit in registry.units.duplicate():
		if unit == null or not is_instance_valid(unit):
			continue
		if unit.asc != null and unit.asc.manual_time:
			unit.asc.advance_time(delta)
		if not unit.is_dead and unit.brain != null:
			unit.brain.advance()


func mark_brain_dirty(brain: BattleBrain) -> void:
	if brain != null and not _dirty_brains.has(brain):
		_dirty_brains.append(brain)


func _flush_brain_activations() -> void:
	if _dirty_brains.is_empty():
		return
	var batch := _dirty_brains.duplicate()
	_dirty_brains.clear()
	for brain in batch:
		if not is_running:
			return
		if brain == null or not is_instance_valid(brain) or brain.unit == null or brain.unit.is_dead:
			continue
		brain.flush_pending_activations()


func _update_enemy_steering(unit: BattleUnit, player_pos: Vector2) -> void:
	if unit.brain == null:
		return
	var distance := player_pos.distance_to(unit.position)
	var engage_dist := unit.engage_distance_to(player)
	var in_range := distance <= engage_dist
	var max_sep := maxf(unit.get_move_speed() * (2.6 if in_range else 2.8), 52.0)
	var raw_sep := spatial.compute_separation(unit, 16, 48, max_sep, player_pos, true)
	unit.cached_sep = unit.cached_sep.lerp(raw_sep, 0.55)
	if in_range:
		if not unit.brain.is_physics_processing():
			unit.ensure_soul_abilities_loaded()
			unit.brain.set_physics_process(true)
			unit.sync_asc_processing()
			if CombatTelemetry.is_unit_detailed(unit):
				events.emit_event(BattleEvent.CATEGORY_BATTLE, "enemy_in_range", {
					"actor_unit": unit,
					"distance": distance,
				}, BattleEvent.IMPORTANCE_DETAIL)
	else:
		if unit.brain.is_physics_processing():
			unit.brain.set_physics_process(false)
			unit.sync_asc_processing()
			if CombatTelemetry.is_unit_detailed(unit):
				events.emit_event(BattleEvent.CATEGORY_BATTLE, "enemy_out_of_range", {
					"actor_unit": unit,
					"distance": distance,
				}, BattleEvent.IMPORTANCE_DETAIL)

	spatial.update(unit)
	if unit.position.distance_squared_to(unit.move_trigger_anchor) >= MOVE_EVENT_STEP_DIST * MOVE_EVENT_STEP_DIST:
		var from_pos := unit.move_trigger_anchor
		unit.move_trigger_anchor = unit.position
		var listeners: Array = _trigger_listeners.get(GameplayTags.Event_Movement_UnitMoved, [])
		if not listeners.is_empty():
			unit.moved.emit(unit, from_pos, unit.position)
		if CombatTelemetry.record_detail_globally or CombatTelemetry.watch_unit_id == unit.get_instance_id():
			events.emit_event(BattleEvent.CATEGORY_BATTLE, "moved", {
				"actor_unit": unit,
				"from": [from_pos.x, from_pos.y],
				"to": [unit.position.x, unit.position.y],
			}, BattleEvent.IMPORTANCE_DETAIL)


func _integrate_enemy_motion(
	unit: BattleUnit,
	delta: float,
	player_pos: Vector2,
	player_r: float
) -> void:
	if unit.brain == null:
		return
	var to_player := player_pos - unit.position
	var d2 := to_player.length_squared()
	var distance := sqrt(d2) if d2 > 0.0001 else 0.0
	if distance > 0.001:
		unit.yaw = atan2(to_player.x, to_player.y)
	var engage_dist := unit.body_radius + player_r + (unit.attack_range if unit.attack_range > 0.0 else 1.5)
	var stop_threshold := engage_dist if unit.is_moving else engage_dist + MOVE_RESUME_HYSTERESIS
	if unit.is_unit_frozen():
		unit.velocity = Vector2.ZERO
		unit.is_moving = false
		return
	if distance <= stop_threshold:
		unit.velocity = Vector2.ZERO
		unit.is_moving = false
		if unit.cached_sep.length_squared() > 0.25:
			var fallback := -to_player / distance if distance > 0.001 else Vector2.RIGHT
			unit.position += unit.cached_sep * delta
			_clamp_unit_outside_player(unit, player_pos, unit.body_radius + player_r, fallback)
			unit.ground_y_dirty = true
		return

	if distance <= 0.001:
		return
	var speed := unit.get_move_speed()
	var dir := to_player / distance
	var min_player_dist := unit.body_radius + player_r
	var stop_dist := maxf(min_player_dist, engage_dist - 1.5)
	var eff_speed := speed
	if unit.hop_move_sync:
		eff_speed = speed * (0.15 + 1.35 * absf(sin(unit.anim_phase * 0.5)))
	var front_block := clampf(-unit.cached_sep.dot(dir) / maxf(speed, 1.0), 0.0, 1.0)
	var step_dist := minf(eff_speed * delta * (1.0 - front_block * FRONT_BLOCK_DAMP), maxf(distance - stop_dist, 0.0))
	unit.velocity = dir * speed
	unit.position += dir * step_dist + unit.cached_sep * delta
	_clamp_unit_outside_player(unit, player_pos, min_player_dist, -dir)
	unit.ground_y_dirty = true
	unit.is_moving = true
	unit.anim_phase += delta * speed * 0.28 * unit.move_phase_scale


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


func units_of_team(team: BattleUnit.Team) -> Array[BattleUnit]:
	return registry.of_team(team)


func enemy_count() -> int:
	return registry.enemy_count()


func units_near(pos: Vector2, radius: float) -> Array[BattleUnit]:
	return spatial.near(pos, radius)


func spawn_one() -> void:
	if spawn_enemy.is_valid():
		spawn_enemy.call()


func tick_count() -> int:
	return _tick_count


func tick_seconds() -> float:
	return clock.tick_seconds


func ticks_for_seconds(seconds: float) -> int:
	return clock.ticks_for_seconds(seconds)


func elapsed_seconds() -> float:
	return float(_tick_count) * tick_seconds()


func log_line(text: String, color: String = "white") -> void:
	var line := "[%5.2fs] %s" % [elapsed_seconds(), text]
	events.emit_event(
		BattleEvent.CATEGORY_LOG,
		"line",
		{"text": line, "color": color},
		BattleEvent.IMPORTANCE_IMPORTANT
	)


func _on_unit_died(unit: BattleUnit) -> void:
	if unit == player:
		is_running = false
		return
	spatial.unregister(unit)
	registry.remove(unit)
	_loot.roll(unit, rng, loot_rarity)
	if recycle_enemy.is_valid():
		recycle_enemy.call_deferred(unit)
	else:
		unit.cleanup_asc()
		unit.queue_free()

