class_name SoulLoadout
extends RefCounted

var unit: BattleUnit
var souls: Array[SoulData] = []
var slots: Array[SoulSlot] = []
var abilities: Array[AutoCastAbility] = []
var runtimes: Array[SoulRuntime] = []
var event_runners: Array[SoulEventRunner] = []
var _event_states: Array[SoulEventRunner.SharedState] = []


static func collect_passive_effects(soul_list: Array[SoulData]) -> Array[CombatEffectDef]:
	var effects: Array[CombatEffectDef] = []
	for soul in soul_list:
		if soul == null:
			continue
		for effect in soul.passive_effects():
			if effect != null:
				effects.append(effect)
	return effects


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
	_create_event_runners()
	recompute_auras()


func recompute_auras() -> void:
	var weather: WeatherDef = null
	if unit != null and unit.battle != null and unit.battle.weather != null:
		weather = unit.battle.weather.active_def()
	SoulAuraSolver.recompute(runtimes, _collect_vessels(), true, weather)
	if unit != null and unit.brain != null:
		unit.brain.mark_dirty()


func runtime_for_source_index(index: int) -> SoulRuntime:
	if index >= 0 and index < runtimes.size():
		return runtimes[index]
	return null


func has_trigger(event_tag: StringName) -> bool:
	for runner in event_runners:
		if runner == null or runner.trigger_event_tag != event_tag:
			continue
		if runner.once_per_battle() and runner.fired():
			continue
		return true
	return false


func has_health_trigger_for(ratio: float) -> bool:
	for runner in event_runners:
		if runner == null or runner.trigger_event_tag != GameplayTags.Event_Health_BelowPercent:
			continue
		if runner.once_per_battle() and runner.fired():
			continue
		if ratio < runner.threshold_ratio():
			return true
	return false


func clear() -> void:
	for runtime in runtimes:
		if runtime != null:
			SoulRuntimeDB.unregister(runtime)
			runtime.event_runners.clear()
			runtime.owner_unit = null
	for ability in abilities:
		if ability != null:
			ability.soul_runtime = null
			ability.unit_soul_abilities.clear()
			ability.status_applied.disconnect(_on_status_applied)
	abilities.clear()
	runtimes.clear()
	event_runners.clear()
	_event_states.clear()


func reset_event_locks() -> void:
	for st in _event_states:
		if st != null:
			st.reset_activation_lock()


func advance_event_locks(base_units: int) -> void:
	if base_units <= 0:
		return
	for st in _event_states:
		if st != null:
			st.advance_activation_lock(base_units)


func _create_abilities() -> void:
	abilities.clear()
	for i in souls.size():
		var soul := souls[i]
		var ability: AutoCastAbility = null
		if soul != null and soul.is_active_soul():
			ability = AutoCastAbility.new()
			var base_cd := float(
					soul.base_attributes.get(
							SoulAttrKeys.COOLDOWN_MAX,
							soul.base_attributes.get(String(SoulAttrKeys.COOLDOWN_MAX), 0.0)
				)
			)
			ability.apply_soul(soul, base_cd)
			ability.apply_soul_emotions()
			ability.status_applied.connect(_on_status_applied)
			unit.brain.add_ability(ability)
		abilities.append(ability)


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


func _create_event_runners() -> void:
	event_runners.clear()
	_event_states.clear()
	var pending: Array[Dictionary] = []
	for i in runtimes.size():
		var runtime := runtimes[i]
		if runtime == null or runtime.soul == null:
			continue
		for raw_hook in runtime.combat_soul.event_hooks():
			if not (raw_hook is Dictionary):
				continue
			var hook := raw_hook as Dictionary
			var events := _hook_events(hook)
			if events.is_empty():
				continue
			pending.append({
				"priority": int(hook.get("priority", SoulEvents.Priority.MEDIUM)),
				"index": i,
				"runtime": runtime,
				"hook": hook,
				"events": events,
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
		var hook := item["hook"] as Dictionary
		var source_index := int(item["index"])
		var shared_state := SoulEventRunner.SharedState.new()
		_event_states.append(shared_state)
		for tag in item["events"]:
			var runner := SoulEventRunner.new(
					hook,
					tag as StringName,
					runtime,
					unit,
					shared_state
			)
			runner.source_index = source_index
			runner.owner_asc = unit.asc
			unit.asc.grant_ability(runner)
			event_runners.append(runner)
			runtime.event_runners.append(runner)


func _hook_events(hook: Dictionary) -> Array[StringName]:
	var events: Array[StringName] = []
	var raw_events: Variant = hook.get("events", [])
	if not (raw_events is Array):
		return events
	for raw_tag in raw_events as Array:
		var tag := StringName(String(raw_tag))
		if tag != &"" and tag != SoulEvents.SELF_USED and not events.has(tag):
			events.append(tag)
	return events


func _collect_vessels() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen_containers: Dictionary = {}
	for runtime in runtimes:
		if runtime == null or runtime.slot == null or runtime.slot.vessel == null:
			continue
		var cname := runtime.slot.container_name
		if seen_containers.has(cname):
			continue
		seen_containers[cname] = true
		result.append({
			"container_name": cname,
			"bonuses": runtime.slot.vessel_bonuses,
		})
	return result
