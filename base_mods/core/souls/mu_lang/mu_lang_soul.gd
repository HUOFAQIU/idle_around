extends SoulData


func _configure() -> void:
	item_name = "母狼"
	set_size(Size.LARGE)
	set_tags([&"Damage"])
	use_rings = 7
	base_attributes = {
		&"cooldown_max": 4.0,
		&"damage": 25.0,
	}
	emotion_ranges = {
		&"cooldown": Vector2(5, 2.5),
		&"damage": Vector2(15, 45),
	}
	set_tooltip("""( {cooldown} 秒 )
> 对血量百分比最低的目标造成 {damage} 点伤害""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.WolfSlash"]


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.deal_damage(ctx.lowest_hp_enemy(), ctx.attr(&"damage"), &"Cue.Combat.WolfSlash")
