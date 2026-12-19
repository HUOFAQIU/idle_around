class_name SoulEventRunner
extends CombatAbility

var hook: Dictionary = {}
var source_runtime: SoulRuntime
var source_index: int = -1
var owner_unit: BattleUnit
var state: SharedState


func _init(
		p_hook: Dictionary = {},
		p_event_tag: StringName = &"",
		p_source_runtime: SoulRuntime = null,
		p_owner: BattleUnit = null,
		p_state: SharedState = null
) -> void:
	hook = p_hook
	source_runtime = p_source_runtime
	owner_unit = p_owner
	state = p_state if p_state != null else SharedState.new()
	trigger_event_tag = p_event_tag
	ability_tag = SoulEvents.ability_tag_for(p_event_tag)
	ability_name = _label()


func fired() -> bool:
	return state != null and state.fired


func run_count() -> int:
	return state.run_count if state != null else 0


func once_per_battle() -> bool:
	return bool(hook.get("once_per_battle", false))


func threshold_ratio() -> float:
	return float(hook.get("threshold_ratio", 0.5))


func activation_lock_units() -> int:
	if hook.has("activation_lock_units"):
		return maxi(int(hook["activation_lock_units"]), 0)
	var use_lock := bool(hook.get("use_activation_lock", trigger_event_tag == SoulEvents.ENEMY_CLICKED))
	return ChargedAbility.ACTIVATION_LOCK_UNITS if use_lock else 0


func activation_lock_seconds() -> float:
	if state == null:
		return 0.0
	return float(state.activation_lock_units) / float(ChargedAbility.UNITS_PER_SECOND)


func _activate_ability() -> bool:
	if not _can_fire():
		return false

	var handler: Variant = hook.get("handler", Callable())
	if not (handler is Callable) or not (handler as Callable).is_valid():
		return false

	var payload := _payload()
	if not _conditions_match(payload):
		return false

	var parent_trace := _trace(payload)
	if parent_trace.root_id > 0 and parent_trace.root_id == state.last_root_trace_id:
		return false

	state.is_executing = true
	state.last_root_trace_id = parent_trace.root_id
	state.run_count += 1
	_mark_triggered()

	var battle := owner_unit.battle
	var label := _label()
	var source_label := source_runtime.display_name() if source_runtime != null else ""
	var trace := parent_trace.child("ability:" + source_label + ":" + label)
	var event_target := _event_target(payload)

	_record_trigger(battle, source_label, label, trace)

	var auto_ability := source_runtime.ability as AutoCastAbility if source_runtime != null else null
	var ctx := SoulCombatCtx.new()
	ctx.owner_unit = owner_unit
	ctx.source_runtime = source_runtime
	ctx.battle = battle
	ctx.trace = trace
	ctx.ability_name = label
	ctx.cast_ability = auto_ability
	ctx.event_tag = trigger_event_tag
	ctx.event_target = event_target
	ctx.event_payload = payload
	ctx.crit_multiplier = _roll_crit(battle)
	(handler as Callable).call(ctx)

	state.is_executing = false
	return true


func _can_fire() -> bool:
	if state.is_executing:
		return false
	if (
			hook.is_empty()
			or owner_unit == null
			or not is_instance_valid(owner_unit)
			or owner_unit.is_dead
	):
		return false
	if once_per_battle() and state.fired:
		return false
	if activation_lock_units() > 0 and state.activation_lock_units > 0:
		return false
	return true


func _mark_triggered() -> void:
	var lock := activation_lock_units()
	if lock > 0:
		state.activation_lock_units = lock
	if once_per_battle():
		state.fired = true


func _record_trigger(
		battle: BattleManager,
		source_label: String,
		label: String,
		trace: CombatTrace
) -> void:
	if battle != null:
		battle.events.emit_event(BattleEvent.CATEGORY_TRIGGER, "fired", {
			"actor_unit": owner_unit,
			"soul": source_label,
			"trigger": label,
			"trigger_name": String(hook.get("name", "")),
			"event": String(trigger_event_tag),
			"trace": trace,
		}, BattleEvent.IMPORTANCE_IMPORTANT)
		if source_runtime != null:
			source_runtime.add_counter("triggers_fired")
			source_runtime.set_counter_timestamp("last_trigger_t", battle.elapsed_seconds())


func _conditions_match(payload: Dictionary) -> bool:
	if not _matches_ring(payload):
		return false

	match trigger_event_tag:
		GameplayTags.Event_Health_BelowPercent:
			return _matches_health_threshold(payload)
		GameplayTags.Event_Combat_SoulUsed:
			return _matches_soul_use(payload)
		GameplayTags.Event_Combat_DamageDealt:
			return _matches_damage(payload)
		GameplayTags.Event_Combat_FreezeApplied, \
				GameplayTags.Event_Combat_SlowApplied, \
				GameplayTags.Event_Combat_SluggishApplied, \
				GameplayTags.Event_Movement_UnitMoved, \
				SoulEvents.ENEMY_CLICKED:
			if not (payload.get("target") is BattleUnit):
				return false
	return true


func _matches_ring(payload: Dictionary) -> bool:
	var event_target := _event_target(payload)
	var respect_ring := bool(hook.get("respect_ring", true))
	var ring_mask := (
			source_runtime.combat_soul.use_ring_mask()
			if (source_runtime != null and source_runtime.soul != null)
			else 0
	)
	if respect_ring and ring_mask > 0 and event_target != null and event_target != owner_unit:
		var ring := (
				NineRings.unit_ring_from_origin(
						event_target.position, owner_unit.position, owner_unit.body_radius
				)
				if owner_unit.team == BattleUnit.Team.ENEMY and event_target.team == BattleUnit.Team.PLAYER
				else NineRings.unit_ring_from_origin(
						owner_unit.position, event_target.position, event_target.body_radius
				)
		)
		if not NineRings.mask_contains_ring(ring_mask, ring):
			return false
	return true


func _matches_health_threshold(payload: Dictionary) -> bool:
	var ratio := float(payload.get("ratio", -1.0))
	if ratio < 0.0:
		ratio = owner_unit.health_percent()
	if ratio >= threshold_ratio():
		return false
	return true


func _matches_soul_use(payload: Dictionary) -> bool:
	var used_runtime: Variant = payload.get("used_runtime", null)
	if used_runtime == null:
		return false
	if not bool(hook.get("allow_self", false)) and used_runtime == source_runtime:
		return false
	return true


func _matches_damage(payload: Dictionary) -> bool:
	if bool(hook.get("ignore_dot", true)) and bool(payload.get("is_dot", false)):
		return false
	if bool(hook.get("require_crit", false)) and not bool(payload.get("is_crit", false)):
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
	var hook_name := String(hook.get("name", ""))
	if not hook_name.is_empty():
		return hook_name
	return SoulEvents.event_label(trigger_event_tag)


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


class SharedState:
	extends RefCounted

	var fired: bool = false
	var run_count: int = 0
	var is_executing: bool = false
	var last_root_trace_id: int = -1
	var activation_lock_units: int = 0

	func advance_activation_lock(base_units: int) -> void:
		if activation_lock_units > 0 and base_units > 0:
			activation_lock_units = maxi(activation_lock_units - base_units, 0)

	func reset_activation_lock() -> void:
		activation_lock_units = 0
