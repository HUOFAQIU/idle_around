class_name BattleStateSnapshot
extends RefCounted


static func build(
		battle: BattleManager,
		map_run: MapRun,
		meta: Dictionary,
		map_kills: Dictionary,
		pause_timer: BattlePauseTimer
) -> Dictionary:
	var run_id := int(meta.get("run_id", 0))
	var state := {
		"running": false,
		"elapsed": 0.0,
		"player": {},
		"enemies": [],
		"player_souls": [],
		"map_id": "",
		"map_finished": false,
		"session_state": String(meta.get("state_name", "")),
		"map": {},
		"map_kills": {},
		"pending_spawns": 0,
		"weather": {},
		"paused": pause_timer.is_paused(),
		"pause_reason": pause_timer.reason_name(),
		"auto_resume_remaining_ms": pause_timer.remaining_ms(run_id),
	}
	if battle == null:
		return state

	state["running"] = battle.is_running
	state["elapsed"] = battle.elapsed_seconds()
	state["player"] = _unit_state(battle, battle.player)
	state["weather"] = battle.weather.get_state() if battle.weather != null else {}
	state["map_id"] = map_run.state().get("map_id", "") if map_run != null else ""
	state["map_finished"] = bool(meta.get("cleared_wait", false))
	state["map"] = map_run.state() if map_run != null else {}
	state["pending_spawns"] = int(meta.get("pending", 0))
	var kills := {}
	for id in map_kills:
		kills[String(id)] = map_kills[id]
	state["map_kills"] = kills

	var enemies: Array[Dictionary] = []
	for unit in battle.units:
		if unit != battle.player:
			enemies.append(_unit_state(battle, unit))
	state["enemies"] = enemies
	state["player_souls"] = _collect_player_souls(battle)
	return state


static func _collect_player_souls(battle: BattleManager) -> Array[Dictionary]:
	var player_souls: Array[Dictionary] = []
	var player := battle.player
	if player != null and player.soul_loadout != null:
		for runtime in player.soul_loadout.runtimes:
			if runtime == null:
				continue
			player_souls.append(_ability_state(runtime, runtime.ability))
	return player_souls


static func _ability_state(runtime: SoulRuntime, ability: ChargedAbility) -> Dictionary:
	return {
		"name": runtime.display_name(),
		"cooldown": ability.effective_cooldown() if ability != null else 0.0,
		"charge_ratio": ability.charge_ratio() if ability != null else 0.0,
		"charge_seconds": ability.charge_seconds() if ability != null else 0.0,
		"haste": ability.haste_seconds() if ability != null else 0.0,
		"slow": ability.slow_seconds() if ability != null else 0.0,
		"freeze": ability.freeze_seconds() if ability != null else 0.0,
		"frozen": ability.is_frozen() if ability != null else false,
		"active": ability.is_active if ability != null else false,
		"activation_lock": ability.activation_lock_seconds() if ability != null else 0.0,
	}


static func _attr_value(attr: CombatAttr) -> float:
	return attr.current_value if attr != null else 0.0


static func _unit_state(battle: BattleManager, unit: BattleUnit) -> Dictionary:
	if unit == null:
		return {}
	var soul_names := _soul_names(unit)
	var regen_attr := unit.asc.get_attribute("regen") if unit.asc != null else null
	var poison_attr := unit.asc.get_attribute("poison") if unit.asc != null else null
	var distance_to_player: float = -1.0
	var in_attack_range := false
	if battle != null and battle.player != null:
		distance_to_player = unit.distance_to_unit(battle.player)
		in_attack_range = (
				unit.team == BattleUnit.Team.ENEMY
				and unit.is_in_attack_range(battle.player)
		)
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


static func _soul_names(unit: BattleUnit) -> Array[String]:
	var soul_names: Array[String] = []
	for soul in unit.souls:
		if soul != null:
			soul_names.append(soul.item_name)
	return soul_names
