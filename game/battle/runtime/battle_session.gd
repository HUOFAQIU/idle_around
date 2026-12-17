class_name BattleSession extends Node

signal battle_started(battle: BattleManager)
signal battle_ended()
signal player_spawned(unit: BattleUnit)

enum SessionState {
	STOPPED,
	RUNNING,
	MAP_CLEARED_WAIT,
	PLAYER_DEAD_WAIT,
}

const REVIVE_DELAY: float = 3.0
const MAP_RESTART_DELAY: float = 5.0
const MAX_ENEMY_POOL: int = 512
const MAX_ALIVE_ENEMIES: int = 240
const DEFAULT_SPAWN_MIN_LOGIC: float = 96.0
const DEFAULT_SPAWN_MAX_LOGIC: float = 128.0

var units_root: Node
var attach_observers: Callable = Callable()
var loot_sink: Callable = Callable()
var on_monster_seen: Callable = Callable()
var on_enemy_killed_hook: Callable = Callable()
var spawn_radius_min_logic: float = 0.0
var spawn_radius_max_logic: float = 0.0

var run_id: int = 0
var player_profile: PlayerProfile
var run_modifiers: MapRunModifiers = MapRunModifiers.new()
var battle: BattleManager
var loadout: BattleLoadoutBuilder.Snapshot
var wait_remaining: float = 0.0
var _build_loadout: Callable

var _map_item: MapItemData
var _map_run: MapRun
var _pending_spawns: Array[Dictionary] = []
var session_state: SessionState = SessionState.STOPPED
var _manual_time: bool = false
var _map_kills: Dictionary = {}
var _last_boss_absorb: Dictionary = {}
var _enemy_pool: Array[BattleUnit] = []


func _physics_process(delta: float) -> void:
	if battle == null or battle.clock == null or battle.clock.manual:
		return
	advance(delta)


func start_with_slots(slots: Array[SoulSlot], map_item: MapItemData) -> void:
	start(map_item, BattleLoadoutBuilder.from_slots.bind(slots))


func start(map_item: MapItemData, build_loadout: Callable) -> void:
	var manual := _manual_time
	stop()
	_manual_time = manual
	run_id += 1
	_build_loadout = build_loadout
	loadout = _build_loadout.call()
	_map_item = map_item
	_map_run = MapRun.new(map_item.map_data, run_modifiers) if map_item != null else null

	battle = BattleManager.new()
	battle.name = "BattleManager"
	add_child(battle)
	battle.recycle_enemy = _recycle_enemy
	battle.loot_sink = loot_sink
	battle.setup()
	battle.map_data = _map_item.map_data if _map_item != null else null
	battle.weather.setup(
			battle,
			WeatherCatalog.resolve_map_weather_id(battle.map_data, run_modifiers)
	)
	var base_rarity := (
			_map_item.effective_rarity()
			if _map_item != null
			else SoulEmotion.DEFAULT_RARITY
	)
	battle.loot_context = LootContext.from_rarity(base_rarity)
	if run_modifiers != null:
		run_modifiers.apply_to_loot_context(battle.loot_context)
	battle.loot_rarity = battle.loot_context.rarity
	battle.clock.manual = _manual_time
	if attach_observers.is_valid():
		attach_observers.call(battle)

	battle.player = _spawn_player()
	player_spawned.emit(battle.player)
	CombatTelemetry.begin_run(run_id, battle, battle.player.loadout)
	CombatTelemetry.watch_unit(battle.player)
	session_state = SessionState.RUNNING
	battle.begin()
	battle.log_line("========== 战斗开始 ==========", Color.YELLOW)
	for unit in battle.units:
		battle.log_line("%s  HP %.0f" % [unit.unit_name, unit.health_attr.current_value])
	if _map_run != null:
		_enqueue_spawns(_map_run.take_initial_spawns(battle.rng))
	_drain_pending_spawns()
	battle_started.emit(battle)


func stop() -> void:
	run_id += 1
	_manual_time = false
	CombatTelemetry.end_run("clear")
	for rt in SoulRuntimeDB.player_runtimes():
		rt.clear_display()
	SoulRuntimeDB.clear()
	_enemy_pool.clear()
	for child in units_root.get_children():
		if child is BattleUnit:
			var unit := child as BattleUnit
			if unit.died.is_connected(_on_player_died):
				unit.died.disconnect(_on_player_died)
			if unit.died.is_connected(_on_enemy_died):
				unit.died.disconnect(_on_enemy_died)
			unit.cleanup_asc()
		child.queue_free()
	if battle != null:
		if battle.clock.ticked.is_connected(_advance_wait):
			battle.clock.ticked.disconnect(_advance_wait)
		battle.is_running = false
		battle.queue_free()
		battle = null
	loadout = null
	_build_loadout = Callable()
	wait_remaining = 0.0
	_map_item = null
	_map_run = null
	_pending_spawns.clear()
	session_state = SessionState.STOPPED
	_map_kills.clear()
	_last_boss_absorb.clear()
	battle_ended.emit()


func spawn_monster_for_test(monster_id: StringName) -> bool:
	if battle == null or not battle.is_running:
		return false
	if ContentDB.get_monster(monster_id) == null:
		return false
	return _spawn_enemy({"monster_id": monster_id, "level": 1, "is_test": true})


func set_manual_time(enabled: bool) -> bool:
	if battle == null or battle.clock == null or not battle.is_running:
		return false
	_manual_time = enabled
	battle.clock.manual = enabled
	for unit in battle.units:
		if unit != null and unit.asc != null:
			unit.asc.manual_time = enabled
	return true


func step_ticks(count: int) -> bool:
	if battle == null or battle.clock == null or not battle.clock.manual:
		return false
	var delta := battle.clock.tick_seconds
	for _index in maxi(count, 0):
		if battle == null or (not battle.is_running and wait_remaining <= 0.0):
			return false
		var current := battle
		battle.clock.advance(delta)
		if battle != current or not battle.is_running:
			continue
		advance(delta)
		battle.advance_units(delta)
		battle.advance_projectiles(delta)
		battle.advance(delta)
	return true


func get_boss_countdown() -> float:
	return _map_run.boss_countdown_seconds() if _map_run != null else 0.0


func get_map_phase() -> int:
	return _map_run.phase() if _map_run != null else MapRun.Phase.CLEARED


func get_boss_absorb_info() -> Dictionary:
	return _last_boss_absorb


func get_map_progress() -> Vector2i:
	return _map_run.progress() if _map_run != null else Vector2i.ZERO


func get_state() -> Dictionary:
	var state := {
		"running": false,
		"elapsed": 0.0,
		"player": {},
		"enemies": [],
		"player_souls": [],
		"map_id": "",
		"map_finished": false,
		"map": {},
		"map_kills": {},
		"pending_spawns": 0,
		"weather": {},
	}
	if battle == null:
		return state

	state["running"] = battle.is_running
	state["elapsed"] = battle.elapsed_seconds()
	state["player"] = _unit_state(battle.player)
	state["weather"] = battle.weather.get_state() if battle.weather != null else {}
	state["map_id"] = _map_run.state().get("map_id", "") if _map_run != null else ""
	state["map_finished"] = session_state == SessionState.MAP_CLEARED_WAIT
	state["session_state"] = SessionState.keys()[session_state]
	state["map"] = _map_run.state() if _map_run != null else {}
	state["pending_spawns"] = _pending_spawns.size()
	var kills := {}
	for id in _map_kills:
		kills[String(id)] = _map_kills[id]
	state["map_kills"] = kills

	var enemies: Array[Dictionary] = []
	for unit in battle.units:
		if unit != battle.player:
			enemies.append(_unit_state(unit))
	state["enemies"] = enemies

	_collect_player_souls(state)
	return state


func _ability_state(runtime: SoulRuntime, ability: ChargedAbility) -> Dictionary:
	return {
		"name": runtime.display_name(),
		"cooldown": ability.cooldown if ability != null else 0.0,
		"charge_ratio": ability.charge_ratio() if ability != null else 0.0,
		"charge_seconds": ability.charge_seconds() if ability != null else 0.0,
		"haste": ability.haste_seconds() if ability != null else 0.0,
		"slow": ability.slow_seconds() if ability != null else 0.0,
		"freeze": ability.freeze_seconds() if ability != null else 0.0,
		"frozen": ability.is_frozen() if ability != null else false,
		"active": ability.is_active if ability != null else false,
		"activation_lock": ability.activation_lock_seconds() if ability != null else 0.0,
	}


func _collect_player_souls(state: Dictionary) -> void:
	var player_souls: Array[Dictionary] = []
	var player := battle.player
	if player != null and player.soul_loadout != null:
		for runtime in player.soul_loadout.runtimes:
			if runtime == null:
				continue
			var ability: ChargedAbility = runtime.ability
			player_souls.append(_ability_state(runtime, ability))


	state["player_souls"] = player_souls


func advance(delta: float) -> void:
	if (
			session_state != SessionState.RUNNING
			or battle == null
			or not battle.is_running
			or _map_run == null
	):
		return
	var alive_non_boss := _count_alive_non_boss_enemies() + _pending_spawns.size()
	var due := _map_run.advance(delta, battle.rng, alive_non_boss)
	for req in due:
		if bool(req.get("is_boss", false)):
			_pending_spawns.clear()
			_announce_boss_spawn(req)
			_spawn_enemy(req)
		else:
			_pending_spawns.append(req)
	_drain_pending_spawns()
	_check_map_finished()


func _count_alive_non_boss_enemies() -> int:
	if battle == null:
		return 0
	var count: int = 0
	for enemy in battle.enemies:
		if (
				enemy != null
				and not enemy.is_dead
				and not enemy.is_test_spawn
				and enemy.tier != MonsterData.Tier.BOSS
		):
			count += 1
	return count


func _announce_boss_spawn(req: Dictionary) -> void:
	var boss_id := StringName(req.get("monster_id", &""))
	var boss_data := ContentDB.get_monster(boss_id)
	var boss_name := (
			boss_data.display_name
			if boss_data != null
			and not boss_data.display_name.is_empty()
			else String(boss_id)
	)
	var boss_level := maxi(int(req.get("level", 1)), 1)
	battle.log_line("首领降临：%s（Lv.%d）" % [boss_name, boss_level], Color.YELLOW)
	battle.events.emit_event(BattleEvent.CATEGORY_BATTLE, "boss_spawned", {
		"monster_id": String(boss_id),
		"display_name": boss_name,
		"level": boss_level,
	}, BattleEvent.IMPORTANCE_IMPORTANT)


func _spawn_player() -> BattleUnit:
	var passive_effects := SoulLoadout.collect_passive_effects(loadout.inputs)
	var unit := BattleUnit.create_headless(BattleUnit.Team.PLAYER)
	var profile := player_profile
	if profile == null:
		profile = GameFlow.get_player_profile()
	unit.unit_name = profile.display_name
	unit.max_health = profile.max_health
	unit.body_radius = profile.body_radius
	units_root.add_child(unit)
	unit.setup_from_scene(battle, passive_effects)
	unit.position = Vector2.ZERO
	unit.died.connect(_on_player_died)
	battle.add_unit(unit)

	unit.add_soul_abilities(loadout.inputs, loadout.slots)
	for rt in SoulRuntimeDB.player_runtimes():
		if rt.soul != null and rt.ability != null:
			rt.refresh_from_ability()

	var granted: int = 0
	for ability in unit.soul_loadout.abilities:
		if ability != null:
			granted += 1
	if granted == 0:
		battle.log_line("没有装备主动魂灵 —— 角色不会任何技能", Color.YELLOW)
	return unit


func _drain_pending_spawns() -> void:
	if battle == null:
		return
	while not _pending_spawns.is_empty() and battle.enemy_count() < MAX_ALIVE_ENEMIES:
		var req: Dictionary = _pending_spawns.pop_front()
		_spawn_enemy(req)


func _spawn_enemy(req: Dictionary) -> bool:
	var monster_id: StringName = req.get("monster_id", &"")
	var monster := ContentDB.get_monster(monster_id)
	if monster == null:
		return false
	var is_test := bool(req.get("is_test", false))
	var spawn_level := maxi(int(req.get("level", 1)), 1)
	var unit := _acquire_enemy_unit()
	var is_pooled := unit != null
	if not is_pooled:
		unit = BattleUnit.create_headless(BattleUnit.Team.ENEMY)
	unit.cache_monster_visuals(monster)
	unit.level = spawn_level
	unit.tier = monster.tier
	unit.unit_name = monster.display_name
	var hp_mult := run_modifiers.enemy_hp_mult if run_modifiers != null else 1.0
	var spd_mult := run_modifiers.enemy_speed_mult if run_modifiers != null else 1.0
	unit.max_health = maxf(1.0, monster.max_health_for_level(spawn_level) * maxf(hp_mult, 0.05))
	unit.move_speed = maxf(0.0, monster.move_speed * maxf(spd_mult, 0.05))
	unit.drops = monster.drop_entries()
	unit.souls = monster.soul_list()
	unit.engage_ring = unit.compute_soul_engage_ring()
	unit.absorbed_mob_count = 0
	unit.absorbed_elite_count = 0
	unit.absorbed_rarity_bonus = 0
	if bool(req.get("is_boss", false)):
		_apply_boss_absorption(unit)
	unit.anim_phase = battle.rng.randf() * TAU
	unit.is_test_spawn = is_test
	if is_pooled:
		unit.activate_from_pool(battle)
	else:
		units_root.add_child(unit)
		unit.setup_from_scene(battle)
		unit.died.connect(_on_enemy_died)
	_place_spawned_enemy(unit)
	battle.add_unit(unit)
	if on_monster_seen.is_valid():
		on_monster_seen.call(monster)
	return true


func _apply_boss_absorption(unit: BattleUnit) -> void:
	var absorb := _absorb_remaining_enemies_for_boss()
	unit.absorbed_mob_count = int(absorb["mobs"])
	unit.absorbed_elite_count = int(absorb["elites"])
	unit.absorbed_rarity_bonus = unit.absorbed_mob_count + unit.absorbed_elite_count * 10
	var hp_bonus := (
			float(unit.absorbed_mob_count) * NineRings.absorb_mob_hp_pct
			+ float(unit.absorbed_elite_count) * NineRings.absorb_elite_hp_pct
	)
	if hp_bonus > 0.0:
		unit.max_health = maxf(1.0, unit.max_health * (1.0 + hp_bonus))
	_last_boss_absorb = {
		"mobs": unit.absorbed_mob_count,
		"elites": unit.absorbed_elite_count,
		"hp_bonus_pct": int(roundf(hp_bonus * 100.0)),
		"rarity_hook": unit.absorbed_rarity_bonus,
	}
	if unit.absorbed_mob_count > 0 or unit.absorbed_elite_count > 0:
		battle.log_line(
				"首领吞噬残余敌人：小怪×%d 精英×%d（生命 +%d%%）" % [
					unit.absorbed_mob_count,
					unit.absorbed_elite_count,
					int(roundf(hp_bonus * 100.0)),
			],
				Color.YELLOW
		)
		battle.events.emit_event(
				BattleEvent.CATEGORY_BATTLE,
				"boss_absorbed",
				_last_boss_absorb.duplicate(),
				BattleEvent.IMPORTANCE_IMPORTANT
		)


func _acquire_enemy_unit() -> BattleUnit:
	while not _enemy_pool.is_empty():
		var candidate: BattleUnit = _enemy_pool.pop_back()
		if candidate != null and is_instance_valid(candidate):
			return candidate
	return null


func _recycle_enemy(unit: BattleUnit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	if battle == null or not is_instance_valid(battle) or _enemy_pool.size() >= MAX_ENEMY_POOL:
		unit.cleanup_asc()
		unit.queue_free()
		return
	unit.recycle_to_pool()
	_enemy_pool.append(unit)


func _place_spawned_enemy(unit: BattleUnit) -> void:
	var min_r := (
			spawn_radius_min_logic
			if spawn_radius_min_logic > 0.0
			else (NineRings.max_bounded_radius() + NineRings.ring_width() * 0.5)
	)
	var max_r := spawn_radius_max_logic if spawn_radius_max_logic >= min_r else maxf(
			min_r,
			NineRings.max_bounded_radius() + NineRings.ring_width() * 2.0
	)
	var origin: Vector2 = battle.player.position if battle.player != null else Vector2.ZERO
	unit.position = battle.spatial.find_clear_spawn_pos(
			origin,
			Vector2(min_r, max_r),
			unit.body_radius,
			battle.rng,
			4
	)
	unit.ground_y_dirty = true


func _absorb_remaining_enemies_for_boss() -> Dictionary:
	var mobs: int = 0
	var elites: int = 0
	if battle == null:
		return {"mobs": 0, "elites": 0}
	var to_absorb: Array[BattleUnit] = []
	for enemy in battle.enemies:
		if enemy == null or enemy.is_dead or enemy.is_test_spawn:
			continue
		if enemy.tier == MonsterData.Tier.BOSS:
			continue
		to_absorb.append(enemy)
	for enemy in to_absorb:
		if enemy.tier == MonsterData.Tier.ELITE:
			elites += 1
		else:
			mobs += 1
		battle.absorb_enemy_silent(enemy)
	return {"mobs": mobs, "elites": elites}


func _enqueue_spawns(requests: Array[Dictionary]) -> void:
	for req in requests:
		_pending_spawns.append(req)


func _on_enemy_died(unit: BattleUnit) -> void:
	if (
			unit == null
			or unit.is_test_spawn
			or battle == null
			or not battle.is_running
			or _map_run == null
	):
		return
	var monster := unit.monster_data
	if monster == null:
		return
	var monster_id: StringName = monster.content_id
	_map_kills[monster_id] = int(_map_kills.get(monster_id, 0)) + 1
	if on_enemy_killed_hook.is_valid():
		on_enemy_killed_hook.call(monster.tier)
	var next_spawns := _map_run.on_monster_killed(monster_id, monster.tier, battle.rng)
	for req in next_spawns:
		if bool(req.get("is_boss", false)):
			_announce_boss_spawn(req)
	_enqueue_spawns(next_spawns)


func _check_map_finished() -> void:
	if session_state != SessionState.RUNNING or _map_run == null or battle == null:
		return
	if not _map_run.is_finished() or not _pending_spawns.is_empty():
		return
	for unit in battle.enemies:
		if unit != null and not unit.is_dead:
			return
	session_state = SessionState.MAP_CLEARED_WAIT
	battle.log_line("地图完成，%.0f 秒后重新开始……" % MAP_RESTART_DELAY, Color.YELLOW)
	_begin_wait(MAP_RESTART_DELAY)


func _on_player_died(unit: BattleUnit) -> void:
	if battle == null or battle.player != unit or session_state != SessionState.RUNNING:
		return
	session_state = SessionState.PLAYER_DEAD_WAIT
	battle.log_line("角色倒下了，%.0f 秒后重来……" % REVIVE_DELAY, Color.YELLOW)
	_begin_wait(REVIVE_DELAY)


func _begin_wait(seconds: float) -> void:
	wait_remaining = seconds
	battle.clock.ticked.connect(_advance_wait)


func _advance_wait(delta: float) -> void:
	wait_remaining = maxf(0.0, wait_remaining - delta)
	if wait_remaining <= 0.000001:
		start(_map_item, _build_loadout)


func _attr_value(attr: CombatAttr) -> float:
	return attr.current_value if attr != null else 0.0


func _unit_state(unit: BattleUnit) -> Dictionary:
	if unit == null:
		return {}
	var soul_names := _soul_names(unit)
	var regen_attr := unit.asc.get_attribute("regen") if unit.asc != null else null
	var poison_attr := unit.asc.get_attribute("poison") if unit.asc != null else null
	var distance_to_player: float = -1.0
	var in_attack_range := false
	if battle != null and battle.player != null:
		distance_to_player = unit.distance_to_unit(battle.player)
		in_attack_range = unit.team == BattleUnit.Team.ENEMY and unit.is_in_attack_range(battle.player)
	return {
		"name": unit.unit_name,
		"level": unit.level,
		"tier": unit.tier,
		"hp": _attr_value(unit.health_attr),
		"max_hp": _attr_value(unit.max_health_attr),
		"shield": _attr_value(unit.shield_attr),
		"regen": _attr_value(regen_attr),
		"poison": _attr_value(poison_attr),
		"move_speed": unit.get_move_speed(),
		"dead": unit.is_dead,
		"frozen": unit.asc.has_tag(GameplayTags.State_Frozen) if unit.asc != null else false,
		"swift": unit.asc.has_tag(GameplayTags.State_Swift) if unit.asc != null else false,
		"sluggish": unit.asc.has_tag(GameplayTags.State_Sluggish) if unit.asc != null else false,
		"position": [unit.position.x, unit.position.y],
		"distance_to_player": distance_to_player,
		"in_attack_range": in_attack_range,
		"souls": soul_names,
	}


func _soul_names(unit: BattleUnit) -> Array[String]:
	var soul_names : Array[String] = []
	for soul in unit.souls:
		if soul != null:
			soul_names.append(soul.item_name)
	return soul_names
