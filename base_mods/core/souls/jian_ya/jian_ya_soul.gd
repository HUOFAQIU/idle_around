extends SoulData


func _configure() -> void:
	item_name = "尖牙"
	set_size(Size.SMALL)
	set_tags([&"Damage"])
	use_rings = 3
	base_attributes = {
		&"cooldown_max": 3.0,
		&"damage": 10.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 撕咬血量百分比最低的怪物，造成 {damage} 点伤害""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.FangBite"]


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.deal_damage(ctx.lowest_hp_enemy(), ctx.attr(&"damage"), &"Cue.Combat.FangBite")
