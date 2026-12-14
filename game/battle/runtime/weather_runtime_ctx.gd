class_name WeatherRuntimeCtx
extends RefCounted

const IMMUNE_ALL_TAG: StringName = &"Weather.Immune.All"

var battle: BattleManager
var weather_system: BattleWeatherSystem
var weather: WeatherDef
var source_unit: BattleUnit
var source_team: int = -1
var source_runtime: SoulRuntime
var trace: CombatTrace


func all_units() -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	if battle == null:
		return result
	for u in battle.units:
		if u != null and is_instance_valid(u) and not u.is_dead:
			result.append(u)
	return result


func is_unit_immune(unit: BattleUnit, immune_tag: StringName = &"") -> bool:
	if unit == null or not is_instance_valid(unit) or unit.is_dead or unit.asc == null:
		return true
	if unit.asc.has_tag(IMMUNE_ALL_TAG):
		return true
	if immune_tag != &"" and unit.asc.has_tag(immune_tag):
		return true
	return false


func units_not_immune(immune_tag: StringName = &"") -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	for u in all_units():
		if not is_unit_immune(u, immune_tag):
			result.append(u)
	return result


func deal_weather_damage(
		unit: BattleUnit,
		amount: float,
		hit_cue: StringName = &""
) -> bool:
	if unit == null or not is_instance_valid(unit) or unit.is_dead or unit.asc == null:
		return false
	if amount <= 0.0:
		return false
	var effect := CombatEffectDef.new()
	effect.policy = CombatEffectDef.Policy.INSTANT
	effect.kind = CombatEffectDef.Kind.DEAL_DAMAGE
	effect.base_amount = amount
	var spec := CombatEffectSpec.new(effect, source_unit, 1.0, trace, source_runtime)
	spec.display_name = (
			weather.display_name
			if weather != null
			and not weather.display_name.is_empty()
			else "天气"
	)
	spec.skill_magnitude = amount
	var src_asc := (
			source_unit.asc
			if source_unit != null
			and is_instance_valid(source_unit)
			else unit.asc
	)
	src_asc.apply_effect_spec_to_target(spec, unit.asc)
	if hit_cue != &"" and battle != null:
		battle.events.emit_event(BattleEvent.CATEGORY_CUE, "hit_cue", {
			"actor_unit": source_unit,
			"target_unit": unit,
			"cue_tag": String(hit_cue),
			"direction": 1.0,
			"ring_radius": 0.0,
			"hit_index": 0,
		}, BattleEvent.IMPORTANCE_DETAIL)
	return true


func apply_weather_effect(
		unit: BattleUnit,
		effect: CombatEffectDef,
		duration: float = 0.0
) -> ActiveCombatEffect:
	if (
			unit == null
			or not is_instance_valid(unit)
			or unit.is_dead
			or unit.asc == null
			or effect == null
	):
		return null
	var spec := CombatEffectSpec.new(effect, source_unit, 1.0, trace, source_runtime)
	spec.display_name = (
			weather.display_name
			if weather != null
			and not weather.display_name.is_empty()
			else "天气"
	)
	if duration > 0.0:
		spec.duration = duration
	var src_asc := (
			source_unit.asc
			if source_unit != null
			and is_instance_valid(source_unit)
			else unit.asc
	)
	var active := unit.asc.apply_effect_spec_returning(spec, src_asc)
	if active != null and weather_system != null:
		weather_system.track_active_effect(unit, active)
	return active
