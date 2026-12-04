class_name SoulAbilityRunner
extends CombatAbility


class SharedState:
	extends RefCounted

	var fired: bool = false
	var run_count: int = 0
	var is_executing: bool = false
	var last_root_trace_id: int = -1


var definition: SoulAbility
var source_runtime: SoulRuntime
var source_index: int = -1
var owner_unit: BattleUnit
var state: SharedState


func _init(
	p_definition: SoulAbility = null,
	p_event_tag: StringName = &"",
	p_source_runtime: SoulRuntime = null,
	p_source_index: int = -1,
	p_owner: BattleUnit = null,
	p_state: SharedState = null
) -> void:
	definition = p_definition
	source_runtime = p_source_runtime
	source_index = p_source_index
	owner_unit = p_owner
	state = p_state if p_state != null else SharedState.new()
	trigger_event_tag = p_event_tag
	ability_tag = SoulAbility.ability_tag_for(p_event_tag)
	ability_name = _label()


func fired() -> bool:
	return state != null and state.fired


func run_count() -> int:
	return state.run_count if state != null else 0


func _activate_ability() -> bool:
	if state.is_executing:
		return false
	if definition == null or owner_unit == null or not is_instance_valid(owner_unit) or owner_unit.is_dead:
		return false
	if definition.once_per_battle and state.fired:
		return false

	var payload := _payload()
	if not _conditions_match(payload):
		return false

	var parent_trace := _trace(payload)
	if parent_trace.root_id > 0 and parent_trace.root_id == state.last_root_trace_id:
		return false

	if not definition.prereqs_met(owner_unit.loadout, source_runtime):
		return false

	state.is_executing = true
	state.last_root_trace_id = parent_trace.root_id
	state.run_count += 1
	if definition.once_per_battle:
		state.fired = true

	var battle := owner_unit.battle
	var label := _label()
	var source_label := source_runtime.display_name() if source_runtime != null else ""
	var trace := parent_trace.child("ability:" + source_label + ":" + label)
	var event_target := _event_target(payload)

	if battle != null:
		battle.events.emit_event(BattleEvent.CATEGORY_TRIGGER, "fired", {
			"actor_unit": owner_unit,
			"soul": source_label,
			"trigger": label,
			"trigger_name": definition.ability_name,
			"event": String(trigger_event_tag),
			"trace": trace,
		}, BattleEvent.IMPORTANCE_IMPORTANT)
		if source_runtime != null:
			source_runtime.add_counter("triggers_fired")
			source_runtime.set_counter_timestamp("last_trigger_t", battle.elapsed_seconds())

	var auto_ability := source_runtime.ability as AutoCastAbility if source_runtime != null else null
	var crit_mult := _roll_crit(battle)
	for action in definition.actions:
		if action == null:
			continue
		SoulActionExecutor.execute(
			action,
			owner_unit,
			source_runtime,
			battle,
			trace,
			label,
			event_target,
			crit_mult,
			auto_ability
		)

	state.is_executing = false
	return true


func _conditions_match(payload: Dictionary) -> bool:
	var event_target := _event_target(payload)
	var ring_mask := source_runtime.soul.use_ring_mask() if (source_runtime != null and source_runtime.soul != null) else 0
	if ring_mask > 0 and event_target != null and event_target != owner_unit:
		var ring := (
			NineRings.unit_ring_from_origin(event_target.position, owner_unit.position, owner_unit.body_radius)
			if owner_unit.team == BattleUnit.Team.ENEMY and event_target.team == BattleUnit.Team.PLAYER
			else NineRings.unit_ring_from_origin(owner_unit.position, event_target.position, event_target.body_radius)
		)
		if not NineRings.mask_contains_ring(ring_mask, ring):
			return false

	match trigger_event_tag:
		GameplayTags.Event_Health_BelowPercent:
			var ratio := float(payload.get("ratio", -1.0))
			if ratio < 0.0:
				ratio = owner_unit.health_percent()
			if ratio >= definition.threshold_ratio:
				return false
		GameplayTags.Event_Combat_SoulUsed:
			var used_runtime: Variant = payload.get("used_runtime", null)
			if used_runtime == null:
				return false
			if definition.trigger_filter != null:
				if not definition.trigger_filter.matches(used_runtime, source_runtime):
					return false
			elif used_runtime == source_runtime:
				return false
		GameplayTags.Event_Combat_DamageDealt:
			if definition.ignore_dot and bool(payload.get("is_dot", false)):
				return false
			if definition.require_crit and not bool(payload.get("is_crit", false)):
				return false
		GameplayTags.Event_Combat_FreezeApplied, GameplayTags.Event_Combat_SlowApplied, GameplayTags.Event_Combat_SluggishApplied, GameplayTags.Event_Movement_UnitMoved:
			if not (payload.get("target") is BattleUnit):
				return false
	return true


func _roll_crit(battle: BattleManager) -> float:
	if battle == null or source_runtime == null or source_runtime.attributes == null:
		return 1.0
	var chance := source_runtime.attributes.get_value(SoulAttrKeys.CRIT_CHANCE, 0.0) / 100.0
	if chance <= 0.0 or battle.rng.randf() >= chance:
		return 1.0
	return source_runtime.attributes.get_value(
		SoulAttrKeys.CRIT_MULTIPLIER, SoulAttrKeys.DEFAULT_CRIT_MULTIPLIER
	)


func _label() -> String:
	if definition != null and not definition.ability_name.is_empty():
		return definition.ability_name
	return SoulAbility.event_label(trigger_event_tag)


func _payload() -> Dictionary:
	if current_event_payload is Dictionary:
		return current_event_payload as Dictionary
	return {}


func _trace(payload: Dictionary) -> CombatTrace:
	var value: Variant = payload.get("trace", null)
	if value is CombatTrace:
		return value as CombatTrace
	return CombatTrace.new("event:" + String(trigger_event_tag), null)


func _event_target(payload: Dictionary) -> BattleUnit:
	if not payload.has("target"):
		return owner_unit
	var value: Variant = payload.get("target", null)
	if value is BattleUnit and is_instance_valid(value) and not (value as BattleUnit).is_dead:
		return value as BattleUnit
	return null
