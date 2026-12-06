extends SoulData


func _configure() -> void:
	item_name = "小鹿"
	set_size(Size.SMALL)
	set_tags([&"Heal"])
	base_attributes = {
		&"cooldown_max": 4.0,
		&"heal": 30.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 治疗自身 {heal} 点生命""")


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.heal(ctx.self_unit(), ctx.attr(&"heal"))
