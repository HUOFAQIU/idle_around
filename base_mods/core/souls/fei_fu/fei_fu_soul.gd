extends SoulData


func _configure() -> void:
	item_name = "飞斧"
	set_size(Size.MEDIUM)
	set_types([&"Weapon"])
	set_tags([&"Damage"])
	use_rings = 63
	base_attributes = {
		&"damage": 10.0,
	}
	emotion_ranges = {
		&"damage": Vector2(10, 50),
	}
	set_tooltip("""< 点击 >
> 造成 {damage} 点伤害""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.AxeSlash"]


func event_hooks() -> Array[Dictionary]:
	return [{
		"name": "飞斧",
		"events": [SoulEvents.ENEMY_CLICKED],
		"handler": _on_enemy_clicked,
	},]


func _on_enemy_clicked(ctx: SoulCombatCtx) -> void:
	ctx.deal_damage(ctx.target_from_event(), ctx.attr(&"damage"), &"Cue.Combat.AxeSlash")
