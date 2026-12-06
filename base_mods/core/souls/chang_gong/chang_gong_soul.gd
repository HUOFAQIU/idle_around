extends SoulData


func _configure() -> void:
	item_name = "长弓"
	set_size(Size.LARGE)
	set_tags([&"Damage", &"DamageReference"])
	base_attributes = {
		&"cooldown_max": 4.0,
		&"damage": 50.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 向最多 3 个血量百分比最低的怪物射箭，造成 {damage} 点伤害""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.ArrowHit"]


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.deal_damage(ctx.lowest_hp_enemies(3), ctx.attr(&"damage"), &"Cue.Combat.ArrowHit", 420.0)
