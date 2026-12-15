extends RefCounted

const Common = preload("res://scripts/test_api/common.gd")

const BURN_APPLY : CombatEffectDef = preload("res://base_mods/core/effects/burn_apply.tres")
const BURN_TICK : CombatEffectDef = preload("res://base_mods/core/effects/burn_tick.tres")
const POISON_APPLY : CombatEffectDef = preload("res://base_mods/core/effects/poison_apply.tres")
const POISON_TICK : CombatEffectDef = preload("res://base_mods/core/effects/poison_tick.tres")
const REGEN_APPLY : CombatEffectDef = preload("res://base_mods/core/effects/regen_apply.tres")
const REGEN_TICK : CombatEffectDef = preload("res://base_mods/core/effects/regen_tick.tres")
const FREEZE_UNIT : CombatEffectDef = preload("res://base_mods/core/effects/freeze_unit.tres")
const SWIFT_UNIT : CombatEffectDef = preload("res://base_mods/core/effects/swift_unit.tres")
const SLUGGISH_UNIT : CombatEffectDef = preload("res://base_mods/core/effects/sluggish_unit.tres")


static func start_battle(map_id : StringName = MapCatalog.FOREST_MAP_ID) -> bool:
	var window := _battle_window()
	if window == null:
		push_warning("TestAPI：找不到 BattleWindow")
		return false
	var item := MapCatalog.make_map_item(map_id)
	if item == null:
		push_warning("TestAPI：地图不存在 %s" % map_id)
		return false
	window.start_battle(item)
	return true


static func stop_battle() -> void:
	var window := _battle_window()
	if window != null:
		window.stop_battle()


static func spawn_monster(monster_id : StringName) -> bool:
	var window := _battle_window()
	if window == null:
		return false
	return window.spawn_monster_for_test(monster_id)


static func apply_burn(target : String = "player") -> bool:
	return _apply_dot(BURN_APPLY, BURN_TICK, target)


static func apply_poison(target : String = "player") -> bool:
	return _apply_dot(POISON_APPLY, POISON_TICK, target)


static func apply_regen(target : String = "player") -> bool:
	return _apply_dot(REGEN_APPLY, REGEN_TICK, target)


static func apply_freeze(target : String = "player", seconds : float = 1.0) -> bool:
	var unit: BattleUnit = Common.find_unit(target)
	if unit == null or unit.asc == null or seconds <= 0.0:
		return false
	var spec := CombatEffectSpec.new(FREEZE_UNIT, unit)
	spec.duration = seconds
	unit.asc.apply_effect_spec(spec)
	unit.notify_freeze_applied(unit)
	return true


static func apply_swift(target : String = "enemy", seconds : float = 1.0) -> bool:
	return _apply_movement_status(SWIFT_UNIT, target, seconds)


static func apply_sluggish(target : String = "enemy", seconds : float = 1.0) -> bool:
	return _apply_movement_status(SLUGGISH_UNIT, target, seconds)


static func get_move_speed(target : String = "enemy") -> float:
	var unit: BattleUnit = Common.find_unit(target)
	if unit == null:
		return 0.0
	return unit.get_move_speed()


static func play_claw_cue(target : String = "enemy", direction : int = 1) -> bool:
	var unit: BattleUnit = Common.find_unit(target)
	if unit == null or unit.asc == null:
		return false
	unit.asc.execute_cue(&"Cue.Combat.ClawSlash", {"direction": 1.0 if direction >= 0 else -1.0})
	return true


static func apply_soul_freeze(
		soul_name : String,
		seconds : float = 1.0,
		target : String = "player"
) -> bool:
	if seconds <= 0.0:
		return false
	var charged := _find_equipped_ability(soul_name, target)
	if charged == null:
		return false
	return charged.apply_freeze(seconds)


static func apply_soul_slow(
		soul_name : String,
		seconds : float = 1.0,
		target : String = "player"
) -> bool:
	if seconds <= 0.0:
		return false
	var charged := _find_equipped_ability(soul_name, target)
	if charged == null:
		return false
	return charged.apply_slow(seconds)


static func simulate_soul_used(soul_name : String, target : String = "player") -> bool:
	var charged := _find_equipped_ability(soul_name, target)
	var unit: BattleUnit = Common.find_unit(target)
	if charged == null or unit == null:
		return false
	unit.notify_soul_used(charged)
	return true


static func charge_soul(soul_name : String, seconds : float, target : String = "player") -> bool:
	if seconds <= 0.0:
		return false
	var charged := _find_equipped_ability(soul_name, target)
	if charged == null:
		return false
	charged.add_charge(seconds)
	return true


static func move_unit_to_cell(target : String, cell : Vector2i) -> bool:
	var unit: BattleUnit = Common.find_unit(target)
	if unit == null or unit.battle == null:
		return false
	unit.position = Vector2(cell) * 32.0
	return true


static func damage_unit(target : String = "player", amount : float = 1.0) -> bool:
	var unit: BattleUnit = Common.find_unit(target)
	amount = floorf(amount)
	if unit == null or unit.asc == null or amount <= 0.0:
		return false
	var effect := CombatEffectDef.new()
	effect.policy = CombatEffectDef.Policy.INSTANT
	var modifier := CombatStatModifier.new()
	modifier.attribute_name = "health"
	modifier.operation = CombatStatModifier.Operation.ADD
	modifier.magnitude = -amount
	var modifiers : Array[CombatStatModifier] = [modifier]
	effect.modifiers = modifiers
	unit.asc.apply_gameplay_effect(effect, unit.asc)
	return true


static func has_status(tag : StringName, target : String = "player") -> bool:
	var unit: BattleUnit = Common.find_unit(target)
	return unit != null and unit.asc != null and unit.asc.has_tag(tag)


static func get_battle_state() -> Dictionary:
	var session := _active_session()
	if session == null:
		return {"running": false}
	return session.get_state()


static func get_battle_tick() -> int:
	var battle := _active_battle()
	return 0 if battle == null else battle.tick_count()


static func pause_battle() -> bool:
	var session := _active_session()
	return session != null and session.set_manual_time(true)


static func resume_battle() -> bool:
	var session := _active_session()
	return session != null and session.set_manual_time(false)


static func step_battle(ticks : int = 1) -> bool:
	var session := _active_session()
	return session != null and session.step_ticks(ticks)


static func get_battle_clock() -> Dictionary:
	var session := _active_session()
	if session == null or session.battle == null or session.battle.clock == null:
		return {}
	var clock := session.battle.clock
	return {
		"manual": clock.manual,
		"tick_seconds": clock.tick_seconds,
		"ticks_per_second": clock.ticks_per_second,
	}


static func get_enemy_count() -> int:
	var battle := _active_battle()
	return 0 if battle == null else battle.enemy_count()


static func get_nearest_enemy_distance() -> float:
	var battle := _active_battle()
	if battle == null or battle.player == null:
		return -1.0
	var nearest := INF
	for enemy in battle.enemies:
		if enemy == null or enemy.is_dead:
			continue
		nearest = minf(nearest, enemy.distance_to_unit(battle.player))
	return nearest if nearest != INF else -1.0


static func get_enemies_in_attack_range() -> int:
	var battle := _active_battle()
	if battle == null:
		return 0
	var count: int = 0
	for enemy in battle.enemies:
		if enemy != null and not enemy.is_dead and enemy.is_in_attack_range(battle.player):
			count += 1
	return count


static func get_perf_snapshot() -> Dictionary:
	var battle := _active_battle()
	if battle == null:
		return {}
	var tree := Engine.get_main_loop() as SceneTree
	return {
		"fps": Engine.get_frames_per_second(),
		"elapsed": battle.elapsed_seconds(),
		"node_count": tree.get_node_count() if tree != null else 0,
		"enemies": battle.enemy_count(),
		"enemies_in_attack_range": get_enemies_in_attack_range(),
		"nearest_enemy_distance": get_nearest_enemy_distance(),
	}


static func get_battle_log() -> String:
	if InfoWindow.instance == null:
		return ""
	return InfoWindow.instance.get_log_text()


static func get_fps_text() -> String:
	var window := _battle_window()
	return "" if window == null else window.get_fps_text_for_test()


static func _apply_movement_status(
		effect : CombatEffectDef, target : String, seconds : float
) -> bool:
	var unit: BattleUnit = Common.find_unit(target)
	if unit == null or unit.asc == null or seconds <= 0.0:
		return false
	var spec := CombatEffectSpec.new(effect, unit)
	spec.duration = seconds
	unit.asc.apply_effect_spec(spec)
	return true


static func _apply_dot(
		apply : CombatEffectDef, tick : CombatEffectDef, target : String
) -> bool:
	var unit: BattleUnit = Common.find_unit(target)
	if unit == null or unit.asc == null:
		return false
	unit.asc.apply_gameplay_effect(apply)
	unit.asc.apply_gameplay_effect(tick)
	return true


static func _active_battle() -> BattleManager:
	var window := _battle_window()
	return window.get_battle() if window != null else null


static func _active_session() -> BattleSession:
	var window := _battle_window()
	return window.get_battle_session() if window != null else null


static func _find_equipped_ability(soul_name : String, target : String) -> ChargedAbility:
	var unit: BattleUnit = Common.find_unit(target)
	if unit == null or unit.brain == null:
		return null
	for ability in unit.brain.abilities:
		var charged := ability as ChargedAbility
		if charged != null and charged.ability_name == soul_name:
			return charged
	return null


static func _battle_window() -> BattleWindow:
	var window := Common.find_node_in_scene(BattleWindow) as BattleWindow
	if window != null:
		return window
	var ui := Common.find_node_in_scene(GameUI) as GameUI
	return ui.ensure_panel(&"battle") as BattleWindow if ui != null else null


static func get_monster_ids() -> Array[StringName]:
	return ContentDB.get_monster_ids()


static func get_weather_ids() -> Array[StringName]:
	return WeatherCatalog.get_weather_ids()


static func get_weather_state() -> Dictionary:
	var battle := _active_battle()
	if battle == null or battle.weather == null:
		return {}
	return battle.weather.get_state()


static func set_weather(weather_id: StringName, duration: float = 0.0) -> bool:
	var battle := _active_battle()
	if battle == null or battle.weather == null:
		return false
	return battle.weather.request_weather(weather_id, duration)


static func clear_weather() -> bool:
	var battle := _active_battle()
	if battle == null or battle.weather == null:
		return false
	return battle.weather.clear_override()
