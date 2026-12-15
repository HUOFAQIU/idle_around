class_name CombatComponent
extends RefCounted

signal attribute_changed(
		attribute_name: String,
		old_value: float,
		new_value: float,
		spec: CombatEffectSpec
)
signal effect_applied_to_target(target_asc: CombatComponent, spec: CombatEffectSpec)
signal effect_received(source_asc: CombatComponent, spec: CombatEffectSpec)
signal active_effect_added(active_effect: ActiveCombatEffect)
signal active_effect_removed(active_effect: ActiveCombatEffect)
signal periodic_effect_ticked(active_effect: ActiveCombatEffect, spec: CombatEffectSpec)
signal tag_added(tag: StringName)
signal tag_count_changed(tag: StringName, new_count: int)
signal tag_removed(tag: StringName)
signal ability_granted(ability: CombatAbility)
signal ability_removed(ability: CombatAbility)
@warning_ignore("unused_signal")
signal ability_activation_failed(ability: CombatAbility, reason: int, payload: Dictionary)
signal gameplay_event_received(event_tag: StringName, payload: Variant)

var owner_unit: Node
var manual_time: bool = false
var _attrs: Dictionary = {}
var _active_effects: Array[ActiveCombatEffect] = []
var _active_tags: Dictionary = {}
var _active_abilities: Array[CombatAbility] = []
var _event_abilities: Dictionary = {}


func _init(p_owner: Node = null, is_player: bool = false) -> void:
	owner_unit = p_owner
	_init_default_attrs(is_player)


func get_parent() -> Node:
	return owner_unit


func _init_default_attrs(is_player: bool) -> void:
	_attrs = {
		"max_health": CombatAttr.new(500.0),
		"health": CombatAttr.new(500.0),
		"move_speed": CombatAttr.new(11.0),
		"burn": CombatAttr.new(0.0),
		"shield": CombatAttr.new(0.0),
		"poison": CombatAttr.new(0.0),
		"regen": CombatAttr.new(0.0),
	}
	if is_player:
		_attrs["damage_bonus"] = CombatAttr.new(0.0)


func get_attribute(attribute_name: String) -> CombatAttr:
	return _attrs.get(attribute_name, null) as CombatAttr


func get_all_attributes() -> Dictionary:
	return _attrs


func set_base_value(attribute_name: String, value: float, spec: CombatEffectSpec = null) -> void:
	var attr := get_attribute(attribute_name)
	if attr == null:
		return
	var clamped := _clamp_attr(attribute_name, value)
	attr.base_value = clamped
	_recompute_attr(attribute_name, spec)


func add_tag(tag: StringName) -> void:
	if tag == &"":
		return
	var prev := int(_active_tags.get(tag, 0))
	var next := prev + 1
	_active_tags[tag] = next
	if prev == 0:
		tag_added.emit(tag)
	tag_count_changed.emit(tag, next)


func remove_tag(tag: StringName) -> void:
	if not _active_tags.has(tag):
		return
	var next := int(_active_tags[tag]) - 1
	if next <= 0:
		_active_tags.erase(tag)
		tag_count_changed.emit(tag, 0)
		tag_removed.emit(tag)
	else:
		_active_tags[tag] = next
		tag_count_changed.emit(tag, next)


func has_tag(tag: StringName) -> bool:
	return int(_active_tags.get(tag, 0)) > 0


func grant_ability(ability: CombatAbility) -> void:
	if ability == null or _active_abilities.has(ability):
		return
	ability.owner_asc = self
	_active_abilities.append(ability)
	if ability.trigger_event_tag != &"":
		if not _event_abilities.has(ability.trigger_event_tag):
			_event_abilities[ability.trigger_event_tag] = []
		(_event_abilities[ability.trigger_event_tag] as Array).append(ability)
	ability_granted.emit(ability)


func remove_ability(ability: CombatAbility) -> void:
	if ability == null:
		return
	ability.cancel_ability()
	_active_abilities.erase(ability)
	if ability.trigger_event_tag != &"" and _event_abilities.has(ability.trigger_event_tag):
		(_event_abilities[ability.trigger_event_tag] as Array).erase(ability)
	ability_removed.emit(ability)


func can_activate_ability(ability: CombatAbility) -> bool:
	return ability != null and ability.can_activate()


func send_gameplay_event(event_tag: StringName, payload: Variant = null) -> void:
	gameplay_event_received.emit(event_tag, payload)
	if not _event_abilities.has(event_tag):
		return
	var listeners: Array = (_event_abilities[event_tag] as Array).duplicate()
	for entry in listeners:
		var ab := entry as CombatAbility
		if ab != null and ab.can_activate():
			@warning_ignore("missing_await")
			ab.try_activate(payload)


func apply_gameplay_effect(effect: CombatEffectDef, source_asc: CombatComponent = null) -> void:
	if effect == null:
		return
	var src_unit := source_asc.owner_unit if source_asc != null else owner_unit
	var spec := CombatEffectSpec.new(effect, src_unit)
	if source_asc != null:
		source_asc.apply_effect_spec_to_target(spec, self)
	else:
		apply_effect_spec(spec)


func apply_effect_spec_to_target(spec: CombatEffectSpec, target_asc: CombatComponent) -> void:
	if spec == null or target_asc == null:
		return
	target_asc._receive_effect_spec(spec, self)
	effect_applied_to_target.emit(target_asc, spec)


func apply_effect_spec(spec: CombatEffectSpec) -> void:
	if spec == null:
		return
	_receive_effect_spec(spec, self)


func apply_effect_spec_returning(
		spec: CombatEffectSpec,
		source_asc: CombatComponent = null
) -> ActiveCombatEffect:
	if spec == null:
		return null
	var src := source_asc if source_asc != null else self
	return _receive_effect_spec(spec, src)


func _receive_effect_spec(
		spec: CombatEffectSpec,
		source_asc: CombatComponent
) -> ActiveCombatEffect:
	var def := spec.effect_def
	if def == null:
		return null
	if def.policy == CombatEffectDef.Policy.INSTANT:
		var deltas := _compute_instant_deltas(spec, source_asc)
		spec.calculated_deltas = _apply_base_deltas(deltas, spec)
		effect_received.emit(source_asc, spec)
		return null

	if def.stacking_policy == CombatEffectDef.StackingPolicy.REFRESH_DURATION:
		for existing in _active_effects:
			if existing != null and existing.get_effect_def() == def:
				if def.policy == CombatEffectDef.Policy.DURATION:
					existing.time_remaining = maxf(spec.duration, existing.time_remaining)
				existing.spec = spec
				return existing

	var active := ActiveCombatEffect.new(spec)
	active.time_remaining = spec.duration
	_active_effects.append(active)
	for tag in def.granted_tags:
		add_tag(tag)
	if not def.modifiers.is_empty():
		_recompute_modified_attrs(def.modifiers, spec)
	active_effect_added.emit(active)
	return active


func remove_active_effect(active: ActiveCombatEffect) -> void:
	var idx := _active_effects.find(active)
	if idx < 0:
		return
	_active_effects.remove_at(idx)
	var def := active.get_effect_def()
	if def != null:
		for tag in def.granted_tags:
			remove_tag(tag)
		if not def.modifiers.is_empty():
			_recompute_modified_attrs(def.modifiers, active.spec)
	active_effect_removed.emit(active)


func advance_time(delta: float) -> void:
	if delta <= 0.0 or _active_effects.is_empty():
		return
	var snapshot: Array[ActiveCombatEffect] = _active_effects.duplicate()
	for active in snapshot:
		if not _active_effects.has(active):
			continue
		var def: CombatEffectDef = active.get_effect_def()
		if def == null:
			remove_active_effect(active)
			continue
		_advance_period(active, def, delta)
		if not _active_effects.has(active):
			continue
		if def.policy == CombatEffectDef.Policy.DURATION:
			active.time_remaining -= delta
			if active.time_remaining <= 0.0:
				remove_active_effect(active)


func _advance_period(active: ActiveCombatEffect, def: CombatEffectDef, delta: float) -> void:
	if def.period > 0.0:
		active.period_timer += delta
		while active.period_timer >= def.period and _active_effects.has(active):
			active.period_timer -= def.period
			_execute_periodic_tick(active)


func _execute_periodic_tick(active: ActiveCombatEffect) -> void:
	var spec := active.spec
	if spec == null:
		return
	var source_asc: CombatComponent = null
	if (
			spec.source_unit != null
			and is_instance_valid(spec.source_unit)
			and spec.source_unit.get("asc") is CombatComponent
	):
		source_asc = spec.source_unit.get("asc") as CombatComponent
	var deltas := CombatResolver.evaluate(spec, self, source_asc)
	spec.calculated_deltas = _apply_base_deltas(deltas, spec) if not deltas.is_empty() else {}
	periodic_effect_ticked.emit(active, spec)
	effect_received.emit(source_asc, spec)


func _compute_instant_deltas(spec: CombatEffectSpec, source_asc: CombatComponent) -> Dictionary:
	var deltas := CombatResolver.evaluate(spec, self, source_asc)
	var def := spec.effect_def
	for mod in def.modifiers:
		if mod == null or mod.attribute_name.is_empty():
			continue
		var cur := float(deltas.get(mod.attribute_name, 0.0))
		if mod.operation == CombatStatModifier.Operation.ADD:
			deltas[mod.attribute_name] = cur + mod.magnitude
		elif mod.operation == CombatStatModifier.Operation.PERCENT_ADD:
			var attr := get_attribute(mod.attribute_name)
			if attr != null:
				deltas[mod.attribute_name] = cur + attr.base_value * mod.magnitude
	return deltas


func _apply_base_deltas(deltas: Dictionary, spec: CombatEffectSpec) -> Dictionary:
	var applied: Dictionary = {}
	for attr_name in deltas.keys():
		var key := String(attr_name)
		var delta := float(deltas[attr_name])
		if is_zero_approx(delta):
			continue
		var attr := get_attribute(key)
		if attr == null:
			continue
		var old_val := attr.current_value
		attr.base_value = _clamp_attr(key, attr.base_value + delta)
		_recompute_attr(key, spec)
		var actual := attr.current_value - old_val
		if not is_zero_approx(actual):
			applied[key] = actual
	return applied


func _recompute_modified_attrs(
		modifiers: Array[CombatStatModifier],
		spec: CombatEffectSpec
) -> void:
	var seen: Dictionary = {}
	for mod in modifiers:
		if mod == null or mod.attribute_name.is_empty() or seen.has(mod.attribute_name):
			continue
		seen[mod.attribute_name] = true
		_recompute_attr(mod.attribute_name, spec)


func _recompute_attr(attribute_name: String, spec: CombatEffectSpec) -> void:
	var attr := get_attribute(attribute_name)
	if attr == null:
		return
	var old_val := attr.current_value
	var proposed := _modified_value(attribute_name, attr.base_value)
	var new_val := _clamp_attr(attribute_name, proposed)
	attr.current_value = new_val
	if not is_equal_approx(old_val, new_val):
		attribute_changed.emit(attribute_name, old_val, new_val, spec)
		if attribute_name == "max_health":
			var hp_attr := get_attribute("health")
			if hp_attr != null and hp_attr.current_value > new_val:
				hp_attr.base_value = _clamp_attr("health", new_val)
				_recompute_attr("health", spec)


func _modified_value(attribute_name: String, base_value: float) -> float:
	var add_sum: float = 0.0
	var pct_sum: float = 0.0
	var mul_prod: float = 1.0
	for active in _active_effects:
		var def := active.get_effect_def()
		if def == null or active.is_suppressed:
			continue
		for mod in def.modifiers:
			if mod == null or mod.attribute_name != attribute_name:
				continue
			match mod.operation:
				CombatStatModifier.Operation.ADD:
					add_sum += mod.magnitude
				CombatStatModifier.Operation.PERCENT_ADD:
					pct_sum += mod.magnitude
				CombatStatModifier.Operation.MULTIPLY:
					mul_prod *= mod.magnitude
	return (base_value + add_sum) * (1.0 + pct_sum) * mul_prod


func _clamp_attr(attribute_name: String, proposed: float) -> float:
	match attribute_name:
		"health":
			var max_hp := get_attribute("max_health")
			var cap := max_hp.current_value if max_hp != null else proposed
			return floorf(clampf(proposed, 0.0, cap))
		"max_health", "damage_bonus":
			return floorf(proposed)
		"move_speed":
			return maxf(proposed, 0.0)
		"burn", "shield", "poison", "regen":
			return maxf(floorf(proposed), 0.0)
	return proposed


func execute_cue(tag: StringName, params: Dictionary = {}) -> void:
	if tag == &"" or owner_unit == null or not is_instance_valid(owner_unit):
		return
	var battle: Variant = owner_unit.get("battle")
	if battle != null and battle.get("events") != null:
		var fields: Dictionary = params.duplicate()
		fields["target_unit"] = owner_unit
		fields["cue_tag"] = String(tag)
		battle.events.emit_event(BattleEvent.CATEGORY_CUE, "hit_cue", fields, BattleEvent.IMPORTANCE_DETAIL)


func cleanup() -> void:
	for ab in _active_abilities:
		if ab != null:
			ab.cancel_ability()
	_active_abilities.clear()
	_event_abilities.clear()
	_active_effects.clear()
	_active_tags.clear()
