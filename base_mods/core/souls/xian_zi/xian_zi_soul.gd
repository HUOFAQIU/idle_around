extends SoulData


func _configure() -> void:
	item_name = "仙子"
	set_size(Size.SMALL)
	set_tags([&"Freeze"])
	base_attributes = {
		&"cooldown_max": 5.0,
		&"freeze": 1.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 冻结左右相邻的主动魂灵 {freeze} 秒""")


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.freeze_souls(ctx.adjacent_souls(true), ctx.attr(&"freeze"))
