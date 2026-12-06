extends SoulData


func _configure() -> void:
	item_name = "松鼠"
	set_size(Size.SMALL)
	set_tags([&"Haste"])
	base_attributes = {
		&"cooldown_max": 4.0,
		&"haste": 2.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 加速右侧紧邻的主动魂灵 {haste} 秒""")


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.haste_souls(ctx.right_soul(true), ctx.attr(&"haste"))
