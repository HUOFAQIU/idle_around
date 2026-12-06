extends SoulData


func _configure() -> void:
	item_name = "毒牙"
	set_size(Size.SMALL)
	set_tags([&"Damage", &"Poison"])
	use_rings = 3
	base_attributes = {
		&"cooldown_max": 3.0,
		&"damage": 5.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 撕咬血量百分比最低的怪物，造成 {damage} 点伤害并施加 {poison} 层剧毒

- 剧毒层数为自身伤害的 10%（向上取整）""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.VenomBite"]


func compute_derived(ctx: SoulAuraCtx) -> void:
	ctx.add_derived(&"poison", ceilf(ctx.self_pre_derived(&"damage") * 0.1))


func on_use(ctx: SoulCombatCtx) -> void:
	var target := ctx.lowest_hp_enemy()
	ctx.deal_damage(target, ctx.attr(&"damage"), &"Cue.Combat.VenomBite")
	ctx.apply_poison(target, ctx.attr(&"poison"))
