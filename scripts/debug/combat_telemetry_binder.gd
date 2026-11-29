class_name CombatTelemetryBinder extends RefCounted

enum BindLevel { NONE, DEATH_ONLY, FULL }

var _record_fn: Callable
var _is_detailed_fn: Callable
var _get_watch_id_fn: Callable
var _bound_units: Dictionary[int, BindLevel] = {}
var _bound_abilities: Dictionary = {}


func _init(record_fn: Callable, is_detailed_fn: Callable, get_watch_id_fn: Callable) -> void:
	_record_fn = record_fn
	_is_detailed_fn = is_detailed_fn
	_get_watch_id_fn = get_watch_id_fn


func clear() -> void:
	_bound_units.clear()
	_bound_abilities.clear()


func bind_unit(unit: BattleUnit) -> void:
	if unit == null or not is_instance_valid(unit) or unit.asc == null:
		return
	var unit_id := unit.get_instance_id()
	var level: BindLevel = _bound_units.get(unit_id, BindLevel.NONE)
	if level == BindLevel.FULL:
		return
	var watch_id := int(_get_watch_id_fn.call())
	var full := unit.team == BattleUnit.Team.PLAYER or unit_id == watch_id
	if not full and level == BindLevel.NONE:
		unit.died.connect(_on_unit_died)
		_bound_units[unit_id] = BindLevel.DEATH_ONLY
		return
	_bound_units[unit_id] = BindLevel.FULL

	if not unit.died.is_connected(_on_unit_died):
		unit.died.connect(_on_unit_died)
	var asc := unit.asc
	asc.tag_added.connect(_on_tag_added.bind(unit))
	asc.tag_count_changed.connect(_on_tag_count_changed.bind(unit))
	asc.tag_removed.connect(_on_tag_removed.bind(unit))
	asc.attribute_changed.connect(_on_attribute_changed.bind(unit))
	asc.effect_applied_to_target.connect(_on_effect_applied_to_target.bind(unit))
	asc.effect_received.connect(_on_effect_received.bind(unit))
	asc.active_effect_added.connect(_on_active_effect_added.bind(unit))
	asc.active_effect_removed.connect(_on_active_effect_removed.bind(unit))
	asc.periodic_effect_ticked.connect(_on_periodic_effect_ticked.bind(unit))
	asc.ability_granted.connect(_on_ability_granted.bind(unit))
	asc.ability_removed.connect(_on_ability_removed.bind(unit))
	asc.ability_activation_failed.connect(_on_ability_activation_failed.bind(unit))
	asc.gameplay_event_received.connect(_on_gameplay_event_received.bind(unit))

	_record_fn.call(CombatTelemetrySchema.BATTLE, "unit_bound", {
		"actor_unit": unit,
		"max_health": unit.max_health,
		"souls": _soul_names(unit),
		"loadout_size": unit.loadout.size(),
	}, CombatTelemetrySchema.DETAIL)


func bind_ability(ability: GameplayAbility, unit: BattleUnit, runtime: SoulRuntime) -> void:
	if ability == null or not is_instance_valid(ability):
		return
	if unit != null and not bool(_is_detailed_fn.call(unit)):
		return
	var ability_id := ability.get_instance_id()
	if _bound_abilities.has(ability_id):
		return
	_bound_abilities[ability_id] = true

	var charged := ability as ChargedAbility
	if charged == null:
		return
	charged.became_ready.connect(_on_ability_became_ready.bind(ability, unit, runtime))
	charged.charge_added.connect(_on_ability_charge_added.bind(ability, unit, runtime))
	charged.status_applied.connect(_on_ability_status_applied.bind(ability, unit, runtime))
	charged.status_expired.connect(_on_ability_status_expired.bind(ability, unit, runtime))


func _on_unit_died(unit: BattleUnit) -> void:
	_bound_units.erase(unit.get_instance_id())
	_record_fn.call(CombatTelemetrySchema.BATTLE, "died", {
		"actor_unit": unit,
		"hp": unit.health_attr.current_value if unit.health_attr != null else 0.0,
	}, CombatTelemetrySchema.IMPORTANT)


func _on_tag_added(tag: StringName, unit: BattleUnit) -> void:
	_record_fn.call(CombatTelemetrySchema.TAG, "added", {
		"actor_unit": unit,
		"tag": String(tag),
	}, CombatTelemetrySchema.DETAIL)


func _on_tag_count_changed(tag: StringName, new_count: int, unit: BattleUnit) -> void:
	_record_fn.call(CombatTelemetrySchema.TAG, "count", {
		"actor_unit": unit,
		"tag": String(tag),
		"count": new_count,
	}, CombatTelemetrySchema.DETAIL)


func _on_tag_removed(tag: StringName, unit: BattleUnit) -> void:
	_record_fn.call(CombatTelemetrySchema.TAG, "removed", {
		"actor_unit": unit,
		"tag": String(tag),
	}, CombatTelemetrySchema.DETAIL)


func _on_attribute_changed(
	attribute_name: String,
	old_value: float,
	new_value: float,
	spec: GameplayEffectSpec,
	unit: BattleUnit
) -> void:
	var fields := _spec_fields(spec)
	fields["actor_unit"] = unit
	fields["attribute"] = attribute_name
	fields["old"] = old_value
	fields["new"] = new_value
	fields["delta"] = new_value - old_value
	_record_fn.call(CombatTelemetrySchema.ATTRIBUTE, "changed", fields, CombatTelemetrySchema.DETAIL)


func _on_effect_applied_to_target(
	target_asc: AbilitySystemComponent,
	spec: GameplayEffectSpec,
	source_unit: BattleUnit
) -> void:
	var fields := _spec_fields(spec)
	fields["actor_unit"] = source_unit
	if target_asc != null and target_asc.get_parent() is BattleUnit:
		fields["target_unit"] = target_asc.get_parent()
	_record_fn.call(CombatTelemetrySchema.EFFECT, "applied", fields, CombatTelemetrySchema.DETAIL)


func _on_effect_received(
	source_asc: AbilitySystemComponent,
	spec: GameplayEffectSpec,
	target_unit: BattleUnit
) -> void:
	if spec == null:
		return
	if spec.period > 0.0:
		return
	var fields := _spec_fields(spec)
	fields["target_unit"] = target_unit
	if source_asc != null and source_asc.get_parent() is BattleUnit:
		fields["actor_unit"] = source_asc.get_parent()
	fields["health_delta"] = float(spec.calculated_deltas.get("health", 0.0))
	fields["shield_delta"] = float(spec.calculated_deltas.get("shield", 0.0))
	var important := target_unit.team == BattleUnit.Team.PLAYER or bool(fields.get("crit", false))
	_record_fn.call(
		CombatTelemetrySchema.EFFECT,
		"received",
		fields,
		CombatTelemetrySchema.IMPORTANT if important else CombatTelemetrySchema.DETAIL
	)


func _on_active_effect_added(active_effect: ActiveGameplayEffect, unit: BattleUnit) -> void:
	if active_effect == null or active_effect.spec == null:
		return
	var spec := active_effect.spec
	var fields := _spec_fields(spec)
	var source_unit := _source_unit(spec)
	fields["actor_unit"] = source_unit if source_unit != null else unit
	fields["target_unit"] = unit
	fields["policy"] = _policy_name(active_effect.get_effect_def())
	fields["duration"] = spec.duration
	fields["remaining"] = active_effect.time_remaining
	fields["stacks"] = active_effect.stack_count
	fields["suppressed"] = active_effect.is_suppressed
	fields["effect_tags"] = _string_array(active_effect.get_effect_def().granted_tags)
	fields["persistent_cues"] = _string_array(active_effect.get_effect_def().persistent_cue_tags)
	_record_fn.call(
		CombatTelemetrySchema.EFFECT,
		"added",
		fields,
		_event_importance(unit, source_unit)
	)


func _on_active_effect_removed(active_effect: ActiveGameplayEffect, unit: BattleUnit) -> void:
	if active_effect == null or active_effect.spec == null:
		return
	var spec := active_effect.spec
	var fields := _spec_fields(spec)
	var source_unit := _source_unit(spec)
	fields["actor_unit"] = source_unit if source_unit != null else unit
	fields["target_unit"] = unit
	fields["stacks"] = active_effect.stack_count
	_record_fn.call(
		CombatTelemetrySchema.EFFECT,
		"removed",
		fields,
		_event_importance(unit, source_unit)
	)


func _on_periodic_effect_ticked(
	_active_effect: ActiveGameplayEffect,
	spec: GameplayEffectSpec,
	unit: BattleUnit
) -> void:
	if spec == null:
		return
	var fields := _spec_fields(spec)
	var source_unit := _source_unit(spec)
	fields["actor_unit"] = source_unit if source_unit != null else unit
	fields["target_unit"] = unit
	fields["health_delta"] = float(spec.calculated_deltas.get("health", 0.0))
	fields["shield_delta"] = float(spec.calculated_deltas.get("shield", 0.0))
	fields["burn_delta"] = float(spec.calculated_deltas.get("burn", 0.0))
	_record_fn.call(CombatTelemetrySchema.EFFECT, "tick", fields, CombatTelemetrySchema.DETAIL)


func _on_ability_granted(ability: GameplayAbility, unit: BattleUnit) -> void:
	_record_fn.call(CombatTelemetrySchema.CAST, "granted", {
		"actor_unit": unit,
		"ability": CombatNames.ability_name(ability),
		"ability_tag": String(ability.ability_tag),
	}, CombatTelemetrySchema.DETAIL)


func _on_ability_removed(ability: GameplayAbility, unit: BattleUnit) -> void:
	_record_fn.call(CombatTelemetrySchema.CAST, "removed", {
		"actor_unit": unit,
		"ability": CombatNames.ability_name(ability),
		"ability_tag": String(ability.ability_tag),
	}, CombatTelemetrySchema.DETAIL)


func _on_ability_activation_failed(
	ability: GameplayAbility,
	reason: int,
	payload: Dictionary,
	unit: BattleUnit
) -> void:
	_record_fn.call(CombatTelemetrySchema.CAST, "blocked", {
		"actor_unit": unit,
		"ability": CombatNames.ability_name(ability),
		"ability_tag": String(ability.ability_tag) if ability != null else "",
		"reason": _activation_error_name(reason),
		"detail": _payload_summary(payload),
	}, CombatTelemetrySchema.IMPORTANT)


func _on_gameplay_event_received(
	event_tag: StringName,
	payload: Variant,
	unit: BattleUnit
) -> void:
	var tag := String(event_tag)
	var important := (
		tag.contains("SoulUsed")
		or tag.contains("FreezeApplied")
		or tag.contains("BelowPercent")
	)
	_record_fn.call(CombatTelemetrySchema.TRIGGER, "event", {
		"actor_unit": unit,
		"event": tag,
		"detail": _payload_summary(payload),
	}, CombatTelemetrySchema.IMPORTANT if important else CombatTelemetrySchema.DETAIL)


func _on_ability_became_ready(
	ability: GameplayAbility,
	unit: BattleUnit,
	runtime: SoulRuntime
) -> void:
	_record_fn.call(
		CombatTelemetrySchema.SOUL,
		"ready",
		_ability_event_fields(ability, unit, runtime),
		CombatTelemetrySchema.DETAIL
	)


func _on_ability_charge_added(
	seconds: float,
	old_seconds: float,
	new_seconds: float,
	trace: CombatTrace,
	ability: GameplayAbility,
	unit: BattleUnit,
	runtime: SoulRuntime
) -> void:
	var fields := _ability_event_fields(ability, unit, runtime)
	fields["amount"] = new_seconds - old_seconds
	fields["old"] = old_seconds
	fields["new"] = new_seconds
	fields["detail"] = "外部充能 %.2f 秒" % seconds
	if trace != null:
		fields["trace"] = trace
	_record_fn.call(
		CombatTelemetrySchema.SOUL,
		"charge",
		fields,
		CombatTelemetrySchema.IMPORTANT if unit.team == BattleUnit.Team.PLAYER else CombatTelemetrySchema.DETAIL
	)


func _on_ability_status_applied(
	status_name: String,
	seconds: float,
	trace: CombatTrace,
	ability: GameplayAbility,
	unit: BattleUnit,
	runtime: SoulRuntime
) -> void:
	var fields := _ability_event_fields(ability, unit, runtime)
	fields["status"] = status_name
	fields["amount"] = seconds
	if trace != null:
		fields["trace"] = trace
	_record_fn.call(
		CombatTelemetrySchema.SOUL,
		"status",
		fields,
		CombatTelemetrySchema.IMPORTANT if unit.team == BattleUnit.Team.PLAYER else CombatTelemetrySchema.DETAIL
	)


func _on_ability_status_expired(
	status_name: String,
	ability: GameplayAbility,
	unit: BattleUnit,
	runtime: SoulRuntime
) -> void:
	var fields := _ability_event_fields(ability, unit, runtime)
	fields["status"] = status_name
	_record_fn.call(
		CombatTelemetrySchema.SOUL,
		"status_end",
		fields,
		CombatTelemetrySchema.IMPORTANT if unit.team == BattleUnit.Team.PLAYER else CombatTelemetrySchema.DETAIL
	)


func _spec_fields(spec: GameplayEffectSpec) -> Dictionary:
	var fields: Dictionary = {}
	if spec == null:
		return fields
	fields["effect"] = CombatNames.effect_name(spec)
	fields["source"] = CombatNames.source_name(spec)
	if spec.has_tag(GameplayTags.Event_Combat_Critical):
		fields["crit"] = true
	var trace := _trace_of_spec(spec)
	if trace != null:
		fields["trace"] = trace
	return fields


func _trace_of_spec(spec: GameplayEffectSpec) -> CombatTrace:
	if spec == null or not (spec.context is SoulEffectContext):
		return null
	return (spec.context as SoulEffectContext).trace


func _source_unit(spec: GameplayEffectSpec) -> BattleUnit:
	if spec == null or spec.context == null:
		return null
	var instigator: Variant = spec.context.instigator
	if is_instance_valid(instigator) and instigator is BattleUnit:
		return instigator as BattleUnit
	var causer: Variant = spec.context.causer
	if is_instance_valid(causer) and causer is BattleUnit:
		return causer as BattleUnit
	return null


func _event_importance(target: BattleUnit, _source: BattleUnit) -> String:
	return (
		CombatTelemetrySchema.IMPORTANT
		if target != null and target.team == BattleUnit.Team.PLAYER
		else CombatTelemetrySchema.DETAIL
	)


func _ability_event_fields(
	ability: GameplayAbility,
	unit: BattleUnit,
	runtime: SoulRuntime
) -> Dictionary:
	var fields: Dictionary = {
		"actor_unit": unit,
		"ability": CombatNames.ability_name(ability),
		"ability_tag": String(ability.ability_tag) if ability != null else "",
	}
	if runtime != null:
		fields["soul"] = runtime.display_name()
		fields["soul_id"] = runtime.id
	return fields


func _soul_names(unit: BattleUnit) -> Array[String]:
	var names: Array[String] = []
	for runtime in unit.loadout:
		if runtime != null:
			names.append(runtime.display_name())
	return names


func _string_array(values: Array) -> Array[String]:
	var result: Array[String] = []
	for value in values:
		result.append(String(value))
	return result


func _policy_name(effect: GameplayEffect) -> String:
	if effect == null:
		return "?"
	var names: Array[String] = ["INSTANT", "DURATION", "INFINITE", "TURN_BASED"]
	return names[effect.policy] if effect.policy >= 0 and effect.policy < names.size() else "?"


func _activation_error_name(reason: int) -> String:
	var names: Array[String] = [
		"ALREADY_ACTIVE",
		"ON_COOLDOWN",
		"FAILED_QUERY",
		"INSUFFICIENT_RESOURCES",
		"BLOCKED_BY_OTHER_ABILITY",
		"INTERNAL_ERROR",
	]
	return names[reason] if reason >= 0 and reason < names.size() else "UNKNOWN"


func _payload_summary(payload: Variant) -> String:
	if payload == null:
		return ""
	if payload is Dictionary:
		var parts: Array[String] = []
		for key in payload:
			var value: Variant = payload[key]
			if value is BattleUnit:
				value = (value as BattleUnit).unit_name
			elif value is GameplayAbility:
				value = CombatNames.ability_name(value as GameplayAbility)
			elif value is SoulData:
				value = (value as SoulData).item_name
			elif value is CombatTrace:
				value = "trace#%d" % (value as CombatTrace).id
			elif value is Vector2i:
				value = "(%d,%d)" % [(value as Vector2i).x, (value as Vector2i).y]
			elif value is Node:
				value = (value as Node).name
			parts.append("%s=%s" % [key, str(value)])
		return ", ".join(parts)
	if payload is GameplayEffectSpec:
		return CombatNames.effect_name(payload)
	if payload is CombatTrace:
		return "trace#%d" % payload.id
	return str(payload).left(200)
