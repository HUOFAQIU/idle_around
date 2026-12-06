extends SoulData

const PROJ_COLOR := Color(0.36, 0.96, 0.44, 1.0)


func _configure() -> void:
	item_name = "吹箭"
	set_size(Size.SMALL)
	set_tags([&"Damage", &"Poison"])
	base_attributes = {
		&"cooldown_max": 3.0,
		&"damage": 10.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 向血量百分比最低的怪物发射吹箭，造成 {damage} 点伤害并施加 {poison} 层剧毒

- 剧毒层数等同于自身伤害（向下取整）""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.PoisonApply"]


func compute_derived(ctx: SoulAuraCtx) -> void:
	ctx.add_derived(&"poison", floorf(ctx.self_pre_derived(&"damage")))


func on_use(ctx: SoulCombatCtx) -> void:
	var target := ctx.lowest_hp_enemy()
	ctx.deal_damage(target, ctx.attr(&"damage"), &"Cue.Combat.PoisonApply", 420.0, PROJ_COLOR)
	ctx.apply_poison(target, ctx.attr(&"poison"), &"", 420.0, PROJ_COLOR)
