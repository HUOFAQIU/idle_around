class_name CombatNames
extends RefCounted


static func effect_name(spec: CombatEffectSpec) -> String:
	if spec == null:
		return "未知效果"
	var effect := spec.effect_def
	if effect == null:
		return "未知效果"
	if effect.is_periodic_status_tick() or effect.kind == CombatEffectDef.Kind.APPLY_STATUS:
		var status_name := effect.status_display_name()
		if not status_name.is_empty():
			return status_name
	if effect.kind == CombatEffectDef.Kind.HEAL:
		return "治疗"
	if effect.kind == CombatEffectDef.Kind.GAIN_SHIELD:
		return "护盾"
	return _fallback_effect_name(spec, effect)


static func _fallback_effect_name(spec: CombatEffectSpec, effect: CombatEffectDef) -> String:
	if effect.granted_tags.has(GameplayTags.State_Frozen):
		return "冻结"
	if effect.granted_tags.has(GameplayTags.State_Swift):
		return "迅捷"
	if effect.granted_tags.has(GameplayTags.State_Sluggish):
		return "迟缓"
	if not spec.display_name.is_empty():
		return spec.display_name
	if not effect.resource_path.is_empty():
		return effect.resource_path.get_file().get_basename()
	return "效果"


static func source_name(spec: CombatEffectSpec) -> String:
	if spec == null:
		return "未知来源"
	if is_instance_valid(spec.source_unit) and spec.source_unit is BattleUnit:
		return (spec.source_unit as BattleUnit).unit_name
	return "未知来源"


static func ability_name(ability: CombatAbility) -> String:
	if ability == null:
		return "???"
	if not ability.ability_name.is_empty():
		return ability.ability_name
	if not ability.ability_tag.is_empty():
		return String(ability.ability_tag)
	return "???"
