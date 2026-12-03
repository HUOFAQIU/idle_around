class_name SoulLoadout extends RefCounted

var unit: BattleUnit
var souls: Array[SoulData] = []
var slots: Array[SoulSlot] = []
var abilities: Array[AutoCastAbility] = []
var runtimes: Array[SoulRuntime] = []
var ability_runners: Array[SoulAbilityRunner] = []


func _init(
	owner_unit: BattleUnit,
	soul_list: Array[SoulData],
	provided_slots: Array[SoulSlot] = []
) -> void:
	unit = owner_unit
	souls = soul_list
	slots = provided_slots
	if slots.is_empty():
		slots = SoulSlot.virtual_slots(souls)
	_create_abilities()
	_apply_slots()
	_create_runtimes()
	_create_unified_runners()
	recompute_auras()


static func collect_passive_effects(soul_list: Array[SoulData]) -> Array[CombatEffectDef]:
	var effects: Array[CombatEffectDef] = []
	for soul in soul_list:
		var passive := soul as PassiveSoulData
		if passive == null:
			continue
		for effect in passive.passive_effects:
			if effect != null:
				effects.append(effect)
	return effects


func recompute_auras() -> void:
	SoulAuraSolver.recompute(runtimes, _collect_vessel_auras())


func runtime_for_source_index(index: int) -> SoulRuntime:
	if index >= 0 and index < runtimes.size():
		return runtimes[index]
	return null


func has_trigger(event_tag: StringName) -> bool:
	for runner in ability_runners:
		if runner == null or runner.trigger_event_tag != event_tag:
			continue
		if runner.definition != null and runner.definition.once_per_battle and runner.fired():
			continue
		return true
	return false


func has_health_trigger_for(ratio: float) -> bool:
	for runner in ability_runners:
		if runner == null or runner.trigger_event_tag != GameplayTags.Event_Health_BelowPercent:
			continue
		var def := runner.definition
		if def == null:
			continue
		if def.once_per_battle and runner.fired():
			continue
		if ratio < def.threshold_ratio:
			return true
	return false


func clear() -> void:
	for runtime in runtimes:
		if runtime != null:
			SoulRuntimeDB.unregister(runtime)
	runtimes.clear()
	ability_runners.clear()


func _create_abilities() -> void:
	abilities.clear()
	for i in souls.size():
		var soul := souls[i]
		var slot: SoulSlot = slots[i] if i < slots.size() else null
		var ability: AutoCastAbility = null
		if soul != null and not (soul is PassiveSoulData):
			var active_list := _active_abilities_for(soul, slot)
			if not active_list.is_empty():
				ability = AutoCastAbility.new()
				var base_cd := float(
					soul.base_attributes.get(
						SoulAttrKeys.COOLDOWN_MAX,
						soul.base_attributes.get(String(SoulAttrKeys.COOLDOWN_MAX), 0.0)
					)
				)
				ability.apply_unified_soul(soul, active_list, base_cd)
				ability.apply_soul_emotions()
				ability.status_applied.connect(_on_status_applied)
				unit.brain.add_ability(ability)
		abilities.append(ability)


func _active_abilities_for(soul: SoulData, slot: SoulSlot) -> Array[SoulAbility]:
	var result: Array[SoulAbility] = []
	for ab in soul.abilities:
		if ab != null and ab.is_active_use():
			result.append(ab)
	if slot != null and slot.vessel != null:
		for ab in slot.vessel.granted_abilities:
			if ab != null and ab.is_active_use():
				result.append(ab)
	return result


func _on_status_applied(status_name: String, _seconds: float, trace: CombatTrace) -> void:
	if status_name == ChargedAbility.STATUS_SLOW:
		unit.notify_slow_applied(trace)


func _apply_slots() -> void:
	var ability_loadout: Array[ChargedAbility] = []
	for ability in abilities:
		if ability != null:
			ability_loadout.append(ability)
	for i in mini(slots.size(), abilities.size()):
		var ability := abilities[i]
		if ability == null or slots[i] == null:
			continue
		ability.soul_container = slots[i].container_name
		ability.soul_column = slots[i].column
		ability.soul_width = slots[i].width
	for ability in ability_loadout:
		ability.unit_soul_abilities = ability_loadout


func _create_runtimes() -> void:
	runtimes.clear()
	for i in souls.size():
		var soul := souls[i]
		if soul == null:
			continue
		var slot: SoulSlot = slots[i] if i < slots.size() else null
		var ability: ChargedAbility = abilities[i] if i < abilities.size() else null
		var runtime := SoulRuntime.new(soul, slot, ability, unit)
		if ability != null:
			ability.linked_attributes = runtime.attributes
		if ability is AutoCastAbility:
			(ability as AutoCastAbility).soul_runtime = runtime
		runtimes.append(runtime)
		if unit.team == BattleUnit.Team.PLAYER:
			SoulRuntimeDB.register(runtime)
		if ability != null and unit.battle != null:
			unit.battle.events.soul_runtime_created.emit(unit, ability, runtime)


func _create_unified_runners() -> void:
	ability_runners.clear()
	var pending: Array[Dictionary] = []
	for i in runtimes.size():
		var runtime := runtimes[i]
		if runtime == null or runtime.soul == null:
			continue
		var all_abilities: Array[SoulAbility] = []
		all_abilities.append_array(runtime.soul.abilities)
		if runtime.slot != null and runtime.slot.vessel != null:
			all_abilities.append_array(runtime.slot.vessel.granted_abilities)
		for ab in all_abilities:
			if ab == null:
				continue
			var passive_events: Array[StringName] = []
			for tag in ab.triggers:
				if tag != &"" and tag != SoulAbility.TRIGGER_ON_USE and not passive_events.has(tag):
					passive_events.append(tag)
			if passive_events.is_empty():
				continue
			pending.append({
				"priority": int(ab.priority),
				"index": i,
				"runtime": runtime,
				"ability": ab,
				"events": passive_events,
			})

	pending.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := int(a["priority"])
		var pb := int(b["priority"])
		if pa != pb:
			return pa < pb
		return int(a["index"]) < int(b["index"])
	)

	for item in pending:
		var runtime := item["runtime"] as SoulRuntime
		var ab := item["ability"] as SoulAbility
		var source_index := int(item["index"])
		var shared_state := SoulAbilityRunner.SharedState.new()
		for tag in item["events"]:
			var runner := SoulAbilityRunner.new(
				ab,
				tag as StringName,
				runtime,
				source_index,
				unit,
				shared_state
			)
			runner.owner_asc = unit.asc
			unit.asc.grant_ability(runner)
			ability_runners.append(runner)
			runtime.ability_runners.append(runner)


func _collect_vessel_auras() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen_containers: Dictionary = {}
	for runtime in runtimes:
		if runtime == null or runtime.slot == null or runtime.slot.vessel == null:
			continue
		var cname := runtime.slot.container_name
		if seen_containers.has(cname):
			continue
		seen_containers[cname] = true
		for aura in runtime.slot.vessel.vessel_auras:
			if aura != null:
				result.append({
					"container_name": cname,
					"aura": aura,
					"scope_to_container": true,
				})
	return result
