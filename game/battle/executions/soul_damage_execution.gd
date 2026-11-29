class_name SoulDamageExecution extends GameplayExecutionCalculation

## 兜底基础伤害（当未使用 Data.SkillMagnitude 时生效）
@export var base_damage: float = 0.0


func execute(spec: GameplayEffectSpec, target_asc: AbilitySystemComponent) -> Dictionary:
	var damage_bonus := 0.0
	var source_asc := _source_asc(spec)
	if source_asc != null:
		var attr := source_asc.get_attribute("damage_bonus")
		if attr != null:
			damage_bonus = maxf(attr.current_value, 0.0)

	var crit_multiplier := CritResolution.multiplier(spec)
	var skill_amount := spec.get_set_by_caller_magnitude(GameplayTags.Data_SkillMagnitude, -1.0) if spec != null else -1.0
	var base := skill_amount if skill_amount >= 0.0 else base_damage
	var damage := maxf(base + damage_bonus, 0.0) * crit_multiplier
	if damage <= 0.0:
		return {}
	CritResolution.inject_if_critical(spec, crit_multiplier)
	return DamageResolver.split_damage(target_asc, damage, 1.0)


func _source_asc(spec: GameplayEffectSpec) -> AbilitySystemComponent:
	if spec == null or spec.context == null:
		return null
	var instigator := spec.context.instigator
	if is_instance_valid(instigator):
		if instigator is AbilitySystemComponent:
			return instigator as AbilitySystemComponent
		var instigator_asc := instigator.get_node_or_null("AbilitySystemComponent")
		if instigator_asc != null:
			return instigator_asc as AbilitySystemComponent
	var causer := spec.context.causer
	if is_instance_valid(causer):
		if causer is AbilitySystemComponent:
			return causer as AbilitySystemComponent
		var causer_asc := causer.get_node_or_null("AbilitySystemComponent")
		if causer_asc != null:
			return causer_asc as AbilitySystemComponent
	return null
