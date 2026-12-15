class_name CombatResolver
extends RefCounted


static func evaluate(
		spec: CombatEffectSpec,
		target: CombatComponent,
		source: CombatComponent = null
) -> Dictionary:
	if spec == null or spec.effect_def == null or target == null:
		return {}
	var def := spec.effect_def
	var weather := _active_weather(target, source)
	var deltas := _evaluate_kind(spec, def, target, source, weather)
	if weather != null and not deltas.is_empty():
		weather.modify_combat_deltas(spec, target, source, deltas)
	return deltas


static func _evaluate_kind(
		spec: CombatEffectSpec,
		def: CombatEffectDef,
		target: CombatComponent,
		source: CombatComponent,
		weather: WeatherDef
) -> Dictionary:
	var deltas: Dictionary = {}
	match def.kind:
		CombatEffectDef.Kind.DEAL_DAMAGE:
			deltas = _eval_damage(spec, def, target, source, weather)
		CombatEffectDef.Kind.GAIN_SHIELD:
			deltas = _eval_shield(spec, def, target, source, weather)
		CombatEffectDef.Kind.HEAL:
			deltas = _eval_heal(spec, def, target, source, weather)
		CombatEffectDef.Kind.APPLY_STATUS:
			deltas = _eval_status_apply(spec, def, target, source, weather)
		CombatEffectDef.Kind.BURN_TICK:
			deltas = _eval_burn_tick(spec, def, target, source, weather)
		CombatEffectDef.Kind.POISON_TICK:
			deltas = _eval_poison_tick(spec, def, target, source, weather)
		CombatEffectDef.Kind.REGEN_TICK:
			deltas = _eval_regen_tick(spec, def, target, source, weather)
		_:
			return {}
	return deltas


static func split_damage(
		target: CombatComponent,
		damage: float,
		shield_factor: float = 1.0
) -> Dictionary:
	var result: Dictionary = {}
	var total_damage := floorf(maxf(damage, 0.0))
	if target == null or total_damage <= 0.0:
		return result

	var shield_attr := target.get_attribute("shield")
	var shield_value := floorf(maxf(shield_attr.current_value, 0.0)) if shield_attr != null else 0.0
	var shield_loss: float = 0.0
	var health_loss := total_damage

	if shield_value > 0.0:
		if shield_factor >= 1.0:
			shield_loss = minf(shield_value, total_damage)
			health_loss = total_damage - shield_loss
		else:
			var shield_damage := floorf(total_damage * shield_factor)
			shield_loss = minf(shield_value, shield_damage)
			if shield_loss >= shield_value:
				health_loss = maxf(total_damage - shield_value * 2.0, 0.0)
			else:
				health_loss = 0.0

	if shield_loss > 0.0:
		result["shield"] = -shield_loss
	if health_loss > 0.0:
		result["health"] = -health_loss
	return result


static func _eval_damage(
		spec: CombatEffectSpec,
		def: CombatEffectDef,
		target: CombatComponent,
		source: CombatComponent,
		weather: WeatherDef = null
) -> Dictionary:
	var damage_bonus: float = 0.0
	if source != null:
		var attr := source.get_attribute("damage_bonus")
		if attr != null:
			damage_bonus = maxf(attr.current_value, 0.0)
	var crit_mult := maxf(spec.crit_multiplier, 0.0)
	var base := spec.skill_magnitude if spec.skill_magnitude >= 0.0 else def.base_amount
	var damage := maxf(base + damage_bonus, 0.0) * crit_mult
	if weather != null:
		damage = weather.modify_effect_magnitude(spec, target, source, def.kind, damage)
	if damage <= 0.0:
		return {}
	if crit_mult > 1.0:
		spec.inject_tag(GameplayTags.Event_Combat_Critical)
	return split_damage(target, damage, 1.0)


static func _eval_shield(
		spec: CombatEffectSpec,
		def: CombatEffectDef,
		target: CombatComponent,
		source: CombatComponent,
		weather: WeatherDef = null
) -> Dictionary:
	var raw := spec.skill_magnitude if spec.skill_magnitude >= 0.0 else def.base_amount
	var crit_mult := maxf(spec.crit_multiplier, 0.0)
	var scaled := maxf(raw * crit_mult, 0.0)
	if weather != null:
		scaled = weather.modify_effect_magnitude(spec, target, source, def.kind, scaled)
	var amount := floorf(maxf(scaled, 0.0))
	if amount <= 0.0:
		return {}
	if crit_mult > 1.0:
		spec.inject_tag(GameplayTags.Event_Combat_Critical)
	return {"shield": amount}


static func _eval_heal(
		spec: CombatEffectSpec,
		def: CombatEffectDef,
		target: CombatComponent,
		source: CombatComponent,
		weather: WeatherDef = null
) -> Dictionary:
	var raw := spec.skill_magnitude if spec.skill_magnitude >= 0.0 else def.base_amount
	var crit_mult := maxf(spec.crit_multiplier, 0.0)
	var scaled := maxf(raw * crit_mult, 0.0)
	if weather != null:
		scaled = weather.modify_effect_magnitude(spec, target, source, def.kind, scaled)
	var heal := floorf(maxf(scaled, 0.0))
	if heal <= 0.0:
		return {}
	if crit_mult > 1.0:
		spec.inject_tag(GameplayTags.Event_Combat_Critical)
	var result: Dictionary = {"health": heal}
	if target != null:
		var cleanse := floorf(heal * def.cleanse_ratio)
		if cleanse > 0.0:
			result["burn"] = -cleanse
			result["poison"] = -cleanse
	return result


static func _eval_status_apply(
		spec: CombatEffectSpec,
		def: CombatEffectDef,
		target: CombatComponent,
		source: CombatComponent,
		weather: WeatherDef = null
) -> Dictionary:
	if def.attribute_name.is_empty():
		return {}
	var raw := spec.skill_magnitude if spec.skill_magnitude >= 0.0 else def.base_amount
	var crit_mult := maxf(spec.crit_multiplier, 0.0)
	var scaled := maxf(raw * crit_mult, 0.0)
	if weather != null:
		scaled = weather.modify_effect_magnitude(spec, target, source, def.kind, scaled)
	var amount := floorf(maxf(scaled, 0.0))
	if amount <= 0.0:
		return {}
	return {def.attribute_name: amount}


static func _eval_burn_tick(
		spec: CombatEffectSpec,
		def: CombatEffectDef,
		target: CombatComponent,
		source: CombatComponent,
		weather: WeatherDef = null
) -> Dictionary:
	var burn_attr := target.get_attribute("burn")
	if burn_attr == null:
		return {}
	var stacks := floori(maxf(burn_attr.current_value, 0.0))
	if stacks <= 0:
		return {}
	var per_stack := def.base_amount if def.base_amount > 0.0 else 1.0
	var damage := float(stacks) * per_stack
	if weather != null:
		damage = weather.modify_effect_magnitude(spec, target, source, def.kind, damage)
	var next_stacks := floori(float(stacks) * (1.0 - def.decay_rate))
	var result := split_damage(target, damage, 0.5)
	result["burn"] = float(next_stacks - stacks)
	return result


static func _eval_poison_tick(
		spec: CombatEffectSpec,
		def: CombatEffectDef,
		target: CombatComponent,
		source: CombatComponent,
		weather: WeatherDef = null
) -> Dictionary:
	var net := _stacks(target, "poison") - _stacks(target, "regen")
	if net <= 0:
		return {}
	var per_stack := def.base_amount if def.base_amount > 0.0 else 1.0
	var raw := float(net) * per_stack
	if weather != null:
		raw = weather.modify_effect_magnitude(spec, target, source, def.kind, raw)
	var amount := floorf(maxf(raw, 0.0))
	if amount <= 0.0:
		return {}
	return {"health": -amount}


static func _eval_regen_tick(
		spec: CombatEffectSpec,
		def: CombatEffectDef,
		target: CombatComponent,
		source: CombatComponent,
		weather: WeatherDef = null
) -> Dictionary:
	var net := _stacks(target, "regen") - _stacks(target, "poison")
	if net <= 0:
		return {}
	var per_stack := def.base_amount if def.base_amount > 0.0 else 1.0
	var raw := float(net) * per_stack
	if weather != null:
		raw = weather.modify_effect_magnitude(spec, target, source, def.kind, raw)
	var amount := floorf(maxf(raw, 0.0))
	if amount <= 0.0:
		return {}
	return {"health": amount}


static func _active_weather(target: CombatComponent, source: CombatComponent) -> WeatherDef:
	for asc in [target, source]:
		if asc == null or asc.owner_unit == null:
			continue
		var battle: Variant = asc.owner_unit.get("battle")
		if battle != null and battle.get("weather") is BattleWeatherSystem:
			return (battle.get("weather") as BattleWeatherSystem).active_def()
	return null


static func _stacks(target: CombatComponent, attr_name: String) -> int:
	var attr := target.get_attribute(attr_name)
	if attr == null:
		return 0
	return floori(maxf(attr.current_value, 0.0))
