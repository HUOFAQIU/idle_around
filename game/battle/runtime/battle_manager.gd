class_name BattleManager extends Node

const TICK_END_PHYSICS_PRIORITY : int = 128

var recycle_enemy: Callable = Callable()
var loot_sink: Callable = Callable()
var loot_rarity: int = SoulEmotion.DEFAULT_RARITY
var loot_context: LootContext = LootContext.new()
var map_data: MapData
var player: BattleUnit
var is_running: bool = false

var events: BattleEventBus = BattleEventBus.new()

var clock: BattleClock

var rng := RandomNumberGenerator.new()

var registry: UnitRegistry = UnitRegistry.new()
var spatial: UnitSpatialIndex = UnitSpatialIndex.new()
var weather: BattleWeatherSystem = BattleWeatherSystem.new()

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
var _motion: CrowdMotionSolver = CrowdMotionSolver.new()
var _trigger_listeners: Dictionary = {}
var _dirty_brains: Array[BattleBrain] = []
var _last_crowd_frame: int = -1
var projectiles: Array[SoulProjectile] = []


func _physics_process(delta: float) -> void:
	if clock != null and (clock.manual or clock.paused):
		return
	advance_projectiles(delta)
	advance(delta)


func setup() -> void:
	process_physics_priority = TICK_END_PHYSICS_PRIORITY
	_tick_count = 0
	_motion.reset()
	_dirty_brains.clear()
	projectiles.clear()
	weather.setup(self, WeatherCatalog.CLEAR_WEATHER_ID)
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
		"souls": unit.loadout.map(func(runtime: SoulRuntime) -> String:
			return runtime.display_name() if runtime != null else ""),
	}, BattleEvent.IMPORTANCE_DETAIL)

	_connect_unit_events(unit)
	if is_running:
		unit.brain.begin_charge()
	if (
			(
					unit.team == BattleUnit.Team.ENEMY
					or (unit.is_friend and unit.attack_ai != MonsterData.AttackAI.SUPPORT_PLAYER)
			)
			and unit.brain != null
	):
		unit.brain.set_physics_process(false)
	if clock != null and unit.asc != null:
		unit.asc.manual_time = clock.manual
	if is_running:
		weather.on_unit_added(unit)


func _connect_unit_events(unit: BattleUnit) -> void:
	if not unit.died.is_connected(_on_unit_died):
		unit.died.connect(_on_unit_died)
	if not unit.moved.is_connected(_on_unit_moved):
		unit.moved.connect(_on_unit_moved)


func _on_unit_moved(unit: BattleUnit, from_pos: Vector2, to_pos: Vector2) -> void:
	for listener in trigger_listeners(GameplayTags.Event_Movement_UnitMoved):
		listener.on_enemy_moved(unit, from_pos, to_pos)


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
	weather.begin()
	UnitTriggerDispatcher.dispatch_battle_started(self)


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
	var cur_frame := Engine.get_process_frames()
	if clock == null or clock.manual or cur_frame != _last_crowd_frame:
		_last_crowd_frame = cur_frame
		_motion.step_enemies(self, registry.enemies, player, spatial, delta)
		if registry.players.size() > 1:
			_motion.step_friends(self, player, delta)
	_tick_count += 1
	weather.advance(delta)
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


func units_of_team(team: BattleUnit.Team) -> Array[BattleUnit]:
	return registry.of_team(team)


func enemy_count() -> int:
	return registry.enemy_count()


func units_near(pos: Vector2, radius: float) -> Array[BattleUnit]:
	return spatial.near(pos, radius)


func tick_count() -> int:
	return _tick_count


func tick_seconds() -> float:
	return clock.tick_seconds


func ticks_for_seconds(seconds: float) -> int:
	return clock.ticks_for_seconds(seconds)


func elapsed_seconds() -> float:
	return float(_tick_count) * tick_seconds()


func log_line(text: String, color: Color = Color.WHITE) -> void:
	var line := "[%5.2fs] %s" % [elapsed_seconds(), text]
	events.emit_event(
			BattleEvent.CATEGORY_LOG,
			"line",
			{"text": line, "color": color},
			BattleEvent.IMPORTANCE_IMPORTANT
	)


func absorb_enemy_silent(unit: BattleUnit) -> void:
	if unit == null or not is_instance_valid(unit) or unit == player:
		return
	unit.is_dead = true
	unit.lifecycle = BattleUnit.LifecycleState.DEAD
	if unit.brain != null:
		unit.brain.set_physics_process(false)
	weather.on_unit_removed(unit)
	spatial.unregister(unit)
	registry.remove(unit)
	if recycle_enemy.is_valid():
		recycle_enemy.call_deferred(unit)
	else:
		unit.cleanup_asc()
		unit.queue_free()


func _on_unit_died(unit: BattleUnit) -> void:
	if unit == player:
		is_running = false
		return
	UnitTriggerDispatcher.dispatch_enemy_killed(self, unit)
	weather.on_unit_removed(unit)
	spatial.unregister(unit)
	registry.remove(unit)
	loot_context.rarity = loot_rarity
	var shared_loot := (
			map_data.loot_table_for_tier(unit.monster_data.tier)
			if map_data != null
			and unit.monster_data != null
			else null
	)
	_loot.roll_with_context(unit, rng, loot_context, shared_loot)
	if recycle_enemy.is_valid():
		recycle_enemy.call_deferred(unit)
	else:
		unit.cleanup_asc()
		unit.queue_free()
