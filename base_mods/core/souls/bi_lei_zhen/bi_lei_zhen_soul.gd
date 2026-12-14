extends SoulData


func _configure() -> void:
	item_name = "避雷针"
	set_size(Size.LARGE)
	set_types([&"Weapon"])
	set_tags([&"Damage", &"DamageReference"])
	base_attributes = {
		&"damage": 50.0,
	}
	emotion_ranges = {
		&"damage": Vector2(10, 100),
	}
	set_tooltip("- 触发冻结、减速或迟缓时，造成 {damage} 点伤害")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.Lightning"]


func event_hooks() -> Array[Dictionary]:
	return [{
		"name": "引雷",
		"events": [
			SoulEvents.FREEZE_APPLIED,
			SoulEvents.SLOW_APPLIED,
			SoulEvents.SLUGGISH_APPLIED,
		],
		"handler": _on_trigger,
	},]


func _on_trigger(ctx: SoulCombatCtx) -> void:
	ctx.deal_damage(ctx.target_from_event(), ctx.attr(&"damage"), &"Cue.Combat.Lightning")
