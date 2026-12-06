extends SoulData


func _configure() -> void:
	item_name = "示例火狼"
	set_size(Size.MEDIUM)
	set_types([&"Wolf", &"Animal"])
	set_tags([&"Damage"])
	base_attributes = {
		&"cooldown_max": 4.0,
		&"damage": 20.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 对最近的怪物造成 {damage} 点伤害""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Mod.ExampleSouls.Fire"]


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.deal_damage(ctx.nearest_enemy(), ctx.attr(&"damage"), &"Cue.Mod.ExampleSouls.Fire")
