class_name UnitTriggerDispatcher
extends RefCounted


static func dispatch_self_event(
	owner: BattleUnit,
	event_tag: StringName,
	event_target: BattleUnit = null,
	parent_trace: CombatTrace = null,
	extra: Dictionary = {}
) -> void:
	if owner == null or owner.is_dead or owner.battle == null or not owner.battle.is_running or owner.asc == null:
		return
	if owner.soul_loadout == null or not owner.soul_loadout.has_trigger(event_tag):
		return
	var trace := parent_trace if parent_trace != null else CombatTrace.new("event:" + String(event_tag), null)
	var payload: Dictionary = extra.duplicate()
	payload["source"] = owner
	payload["target"] = event_target if event_target != null else owner
	payload["trace"] = trace
	owner.asc.send_gameplay_event(event_tag, payload)


static func dispatch_enemy_killed(battle: BattleManager, dead_unit: BattleUnit) -> void:
	if battle == null or not battle.is_running or dead_unit == null:
		return
	var listeners := battle.trigger_listeners(GameplayTags.Event_Combat_EnemyKilled)
	if listeners.is_empty():
		return
	var trace := CombatTrace.new("event:EnemyKilled", null)
	for unit in listeners:
		if unit.team == dead_unit.team or unit.asc == null:
			continue
		if unit.soul_loadout == null or not unit.soul_loadout.has_trigger(GameplayTags.Event_Combat_EnemyKilled):
			continue
		unit.asc.send_gameplay_event(GameplayTags.Event_Combat_EnemyKilled, {
			"source": unit,
			"target": dead_unit,
			"tier": dead_unit.tier,
			"trace": trace,
		})


static func dispatch_from_effect_received(
	target_unit: BattleUnit,
	source_asc: AbilitySystemComponent,
	spec: GameplayEffectSpec
) -> void:
	if target_unit == null or spec == null or target_unit.battle == null or not target_unit.battle.is_running:
		return
	var source_unit: BattleUnit = null
	if source_asc != null and source_asc.get_parent() is BattleUnit:
		source_unit = source_asc.get_parent() as BattleUnit
	var parent_trace: CombatTrace = null
	if spec.context is SoulEffectContext:
		parent_trace = (spec.context as SoulEffectContext).trace

	var health_delta := float(spec.calculated_deltas.get("health", 0.0))
	var shield_delta := float(spec.calculated_deltas.get("shield", 0.0))
	var poison_delta := float(spec.calculated_deltas.get("poison", 0.0))
	var burn_delta := float(spec.calculated_deltas.get("burn", 0.0))
	var is_dot := spec.period > 0.0
	var is_crit := spec.has_tag(GameplayTags.Event_Combat_Critical)

	var damage_dealt := maxf(-health_delta, 0.0) + maxf(-shield_delta, 0.0)
	if damage_dealt > 0.0 and source_unit != null and source_unit != target_unit:
		dispatch_self_event(
			source_unit,
			GameplayTags.Event_Combat_DamageDealt,
			target_unit,
			parent_trace,
			{"amount": damage_dealt, "is_crit": is_crit, "is_dot": is_dot}
		)

	if shield_delta > 0.0:
		dispatch_self_event(
			target_unit,
			GameplayTags.Event_Combat_ShieldGained,
			target_unit,
			parent_trace,
			{"amount": shield_delta, "is_crit": is_crit}
		)

	if health_delta > 0.0 and not is_dot:
		dispatch_self_event(
			target_unit,
			GameplayTags.Event_Combat_HealApplied,
			target_unit,
			parent_trace,
			{"amount": health_delta, "is_crit": is_crit}
		)

	if poison_delta > 0.0 and source_unit != null:
		dispatch_self_event(
			source_unit,
			GameplayTags.Event_Combat_PoisonApplied,
			target_unit,
			parent_trace,
			{"amount": poison_delta, "is_crit": is_crit}
		)

	if burn_delta > 0.0 and source_unit != null:
		dispatch_self_event(
			source_unit,
			GameplayTags.Event_Combat_BurnApplied,
			target_unit,
			parent_trace,
			{"amount": burn_delta, "is_crit": is_crit}
		)


static func on_enemy_moved(
	owner: BattleUnit,
	moving_unit: BattleUnit,
	from_pos: Vector2,
	to_pos: Vector2
) -> void:
	if owner.is_dead or owner.battle == null or not owner.battle.is_running or owner.asc == null:
		return
	if moving_unit == null or moving_unit.is_dead or moving_unit.team == owner.team:
		return
	if owner.soul_loadout == null or not owner.soul_loadout.has_trigger(GameplayTags.Event_Movement_UnitMoved):
		return
	var trace := CombatTrace.new("event:UnitMoved", null)
	owner.asc.send_gameplay_event(GameplayTags.Event_Movement_UnitMoved, {
		"target": moving_unit,
		"from_pos": from_pos,
		"to_pos": to_pos,
		"trace": trace,
	})


static func check_health_triggers(owner: BattleUnit, old_value: float, new_value: float) -> void:
	if owner.is_dead or owner.asc == null or owner.max_health_attr == null or new_value <= 0.0:
		return
	if new_value >= old_value:
		return
	var max_hp := owner.max_health_attr.current_value
	if max_hp <= 0.0:
		return
	var ratio := new_value / max_hp
	if owner.soul_loadout == null or not owner.soul_loadout.has_health_trigger_for(ratio):
		return
	var trace := CombatTrace.new("event:HealthBelowPercent", null)
	owner.asc.send_gameplay_event(GameplayTags.Event_Health_BelowPercent, {
		"target": owner,
		"old": old_value,
		"new": new_value,
		"ratio": ratio,
		"trace": trace,
	})


static func notify_soul_used(
	owner: BattleUnit,
	used: ChargedAbility,
	parent_trace: CombatTrace = null
) -> void:
	if owner.is_dead or owner.battle == null or not owner.battle.is_running or owner.asc == null:
		return
	if owner.soul_loadout == null or not owner.soul_loadout.has_trigger(GameplayTags.Event_Combat_SoulUsed):
		return
	var trace := parent_trace if parent_trace != null else CombatTrace.new("event:SoulUsed", null)
	var used_soul: SoulData = null
	var used_runtime: SoulRuntime = null
	if used is AutoCastAbility:
		var auto := used as AutoCastAbility
		used_soul = auto.soul_data
		used_runtime = auto.soul_runtime
	owner.asc.send_gameplay_event(GameplayTags.Event_Combat_SoulUsed, {
		"target": owner,
		"used_ability": used,
		"used_soul": used_soul,
		"used_runtime": used_runtime,
		"trace": trace,
	})


static func notify_freeze_applied(
	owner: BattleUnit,
	event_target: BattleUnit,
	parent_trace: CombatTrace = null
) -> void:
	if owner.battle == null or not owner.battle.is_running or event_target == null:
		return
	var trace := parent_trace if parent_trace != null else CombatTrace.new("event:FreezeApplied", null)
	for unit in owner.battle.trigger_listeners(GameplayTags.Event_Combat_FreezeApplied):
		if unit.team == event_target.team or unit.asc == null:
			continue
		if unit.soul_loadout == null or not unit.soul_loadout.has_trigger(GameplayTags.Event_Combat_FreezeApplied):
			continue
		unit.asc.send_gameplay_event(GameplayTags.Event_Combat_FreezeApplied, {
			"target": event_target,
			"source": owner,
			"trace": trace,
		})


static func notify_slow_applied(owner: BattleUnit, parent_trace: CombatTrace = null) -> void:
	if owner.battle == null or not owner.battle.is_running:
		return
	var trace := parent_trace if parent_trace != null else CombatTrace.new("event:SlowApplied", null)
	for unit in owner.battle.trigger_listeners(GameplayTags.Event_Combat_SlowApplied):
		if unit.team == owner.team or unit.asc == null:
			continue
		if unit.soul_loadout == null or not unit.soul_loadout.has_trigger(GameplayTags.Event_Combat_SlowApplied):
			continue
		unit.asc.send_gameplay_event(GameplayTags.Event_Combat_SlowApplied, {
			"target": owner,
			"source": owner,
			"trace": trace,
		})


static func apply_trigger_effect(
	owner: BattleUnit,
	effect: GameplayEffect,
	target: BattleUnit,
	magnitude: float,
	suppress_state_log: bool = false,
	trace: CombatTrace = null,
	display_name: String = "",
	soul_runtime: SoulRuntime = null,
	effect_duration: float = 0.0
) -> void:
	if effect == null or owner.asc == null or target == null or target.asc == null:
		return
	var context := SoulEffectContext.new(owner, owner, trace)
	context.soul_runtime = soul_runtime
	context.target_data.append_node(target)
	var spec := GameplayEffectSpec.new(effect, context, 1.0)
	if not display_name.is_empty():
		spec.display_name = display_name
	spec.set_set_by_caller_magnitude(GameplayTags.Data_TriggerMagnitude, magnitude)
	if effect_duration > 0.0:
		spec.duration = effect_duration
	if suppress_state_log:
		spec.inject_tag(BattleUnit.SUPPRESS_STATE_LOG_TAG)
	owner.asc.apply_effect_spec_to_target(spec, target.asc)
	if effect.granted_tags.has(GameplayTags.State_Frozen):
		notify_freeze_applied(owner, target, trace)
