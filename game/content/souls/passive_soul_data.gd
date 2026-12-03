class_name PassiveSoulData
extends SoulData

## 被动效果；用 PassiveEffect（继承 CombatEffectDef）标记，通常用 INFINITE 效果添加属性
@export var passive_effects: Array[CombatEffectDef] = []


func collect_problems() -> Array[String]:
	var problems := super.collect_problems()
	var checked_effects: Dictionary = {}
	for effect in passive_effects:
		if effect != null:
			SoulData.collect_effect_problems(problems, effect, content_id, checked_effects)
	return problems
