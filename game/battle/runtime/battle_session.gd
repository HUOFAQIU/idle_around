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
var build_run_modifiers: Callable = Callable()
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
var pause_timer: BattlePauseTimer = BattlePauseTimer.new()
var _manual_time: bool = false
var _map_kills: Dictionary = {}
var _last_boss_absorb: Dictionary = {}
var _enemy_pool: Array[BattleUnit] = []


func _process(_delta: float) -> void:
	poll_auto_resume()


func _physics_process(delta: float) -> void:
	poll_auto_resume()
	if battle == null or battle.clock == null or battle.clock.manual or is_paused():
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
	if build_run_modifiers.is_valid():
		run_modifiers = build_run_modifiers.call()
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
	battle.clock.paused = false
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
		_pending_spawns.append_array(_map_run.take_initial_spawns(battle.rng))
	_drain_pending_spawns()
	battle_started.emit(battle)


func stop() -> void:
	pause_timer.reset()
	_manual_time = false
	if (
			session_state == SessionState.STOPPED and battle == null
			and _enemy_pool.is_empty() and (units_root == null or units_root.get_child_count() == 0)
	):
		return
	run_id += 1
	CombatTelemetry.end_run("clear")
	for rt in SoulRuntimeDB.player_runtimes():
		rt.clear_display()
	SoulRuntimeDB.clear()
	_enemy_pool.clear()
	_cleanup_units_and_battle()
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


func _cleanup_units_and_battle() -> void:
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


func spawn_monster_for_test(monster_id: StringName) -> bool:
	if battle == null or not battle.is_running:
		return false
	if ContentDB.get_monster(monster_id) == null:
		return false
	return _spawn_enemy({"monster_id": monster_id, "level": 1, "is_test": true})


func set_manual_time(enabled: bool) -> bool:
	if battle == null or battle.clock == null or (not battle.is_running and wait_remaining <= 0.0):
		return false
	_manual_time = enabled
	battle.clock.manual = enabled
	for unit in battle.units:
		if unit != null and unit.asc != null:
			unit.asc.manual_time = enabled
	return true


func _can_step_manually() -> bool:
	return battle != null and battle.clock != null and battle.clock.manual and not is_paused()


func step_ticks(count: int) -> bool:
	if not _can_step_manually():
		return false
	var delta := battle.clock.tick_seconds
	for _index in maxi(count, 0):
		if not _can_step_manually() or (not battle.is_running and wait_remaining <= 0.0):
			return false
		var current := battle
		battle.clock.advance(delta)
		if battle != current or not battle.is_running:
			continue
		_advance_spawns(delta)
		battle.advance_units(delta)
		battle.advance_projectiles(delta)
		battle.advance(delta)
		_check_map_finished()
	return true


func is_paused() -> bool:
	return pause_timer.is_paused()


func is_adjusting() -> bool:
	return pause_timer.is_adjusting()


func is_resume_countdown() -> bool:
	return pause_timer.is_resume_countdown()


func auto_resume_remaining_ms() -> int:
	return pause_timer.remaining_ms(run_id)


func auto_resume_remaining_seconds() -> int:
	return pause_timer.remaining_seconds(run_id)


func set_monotonic_clock(clock_ms: Callable) -> void:
	pause_timer.monotonic_clock_ms = clock_ms


func on_equipment_adjustment_started() -> void:
	if session_state == SessionState.STOPPED or battle == null:
		return
	pause_timer.begin_adjustment()
	_sync_clock_pause()


func on_equipment_adjustment_finished() -> void:
	if session_state == SessionState.STOPPED or battle == null:
		return
	pause_timer.finish_adjustment(session_state == SessionState.RUNNING, run_id)
	_sync_clock_pause()


func poll_auto_resume() -> bool:
	var resumed := pause_timer.poll_resume(
			run_id, session_state == SessionState.RUNNING and battle != null
	)
	_sync_clock_pause()
	return resumed


func resume_from_countdown() -> bool:
	if session_state != SessionState.RUNNING or battle == null:
		return false
	if not pause_timer.is_resume_countdown():
		return false
	pause_timer.reset()
	_sync_clock_pause()
	return true


func _sync_clock_pause() -> void:
	if battle != null and battle.clock != null:
		battle.clock.paused = pause_timer.is_paused()


func get_boss_countdown() -> float:
	return _map_run.boss_countdown_seconds() if _map_run != null else 0.0


func get_map_phase() -> int:
	return _map_run.phase() if _map_run != null else MapRun.Phase.CLEARED


func get_boss_absorb_info() -> Dictionary:
	return _last_boss_absorb


func get_map_progress() -> Vector2i:
	return _map_run.progress() if _map_run != null else Vector2i.ZERO


func get_state() -> Dictionary:
	poll_auto_resume()
	var meta := {
		"state_name": String(SessionState.keys()[session_state]),
		"cleared_wait": session_state == SessionState.MAP_CLEARED_WAIT,
		"pending": _pending_spawns.size(),
		"run_id": run_id,
	}
	return BattleStateSnapshot.build(battle, _map_run, meta, _map_kills, pause_timer)


func advance(delta: float) -> void:
	_advance_spawns(delta)
	_check_map_finished()


func _advance_spawns(delta: float) -> void:
	if (
			session_state != SessionState.RUNNING
			or battle == null
			or not battle.is_running
			or _map_run == null
	):
		return
	var alive_non_boss := _count_alive_non_boss_enemies() + _pending_spawns.size()
	var due := _map_run.advance(delta, battle.rng, alive_non_boss)
	_dispatch_spawn_requests(due)
	_drain_pending_spawns()


func _dispatch_spawn_requests(requests: Array[Dictionary]) -> void:
	for req in requests:
		if bool(req.get("is_boss", false)):
			_pending_spawns.clear()
			_announce_boss_spawn(req)
			_spawn_enemy(req)
		else:
			_pending_spawns.append(req)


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
	if unit == null or not is_instance_valid(unit) or unit.is_queued_for_deletion():
		return
	if (
			battle == null
			or not is_instance_valid(battle)
			or unit.battle != battle
			or _enemy_pool.size() >= MAX_ENEMY_POOL
	):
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
	_dispatch_spawn_requests(next_spawns)


func _check_map_finished() -> void:
	if session_state != SessionState.RUNNING or _map_run == null or battle == null:
		return
	if battle.player != null and battle.player.is_dying():
		return
	if not _map_run.is_finished() or not _pending_spawns.is_empty() or _has_alive_enemies():
		return
	session_state = SessionState.MAP_CLEARED_WAIT
	battle.is_running = false
	battle.log_line("地图完成，%.0f 秒后重新开始……" % MAP_RESTART_DELAY, Color.YELLOW)
	_begin_wait(MAP_RESTART_DELAY)


func _has_alive_enemies() -> bool:
	for unit in battle.enemies:
		if unit != null and not unit.is_dead:
			return true
	return false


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
	if is_paused():
		return
	wait_remaining = maxf(0.0, wait_remaining - delta)
	if wait_remaining <= 0.000001:
		start(_map_item, _build_loadout)
