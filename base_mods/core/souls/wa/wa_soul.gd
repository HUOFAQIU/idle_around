extends SoulData


func _configure() -> void:
	item_name = "蛙"
	set_size(Size.MEDIUM)
	set_tags([&"Slow"])
	base_attributes = {
		&"cooldown_max": 7.0,
		&"slow": 2.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 减速左右相邻的主动魂灵 {slow} 秒""")


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.slow_souls(ctx.adjacent_souls(true), ctx.attr(&"slow"))
