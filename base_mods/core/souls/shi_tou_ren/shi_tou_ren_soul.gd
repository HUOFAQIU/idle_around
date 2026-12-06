extends SoulData

const SLUGGISH_DURATION: float = 1.5


func _configure() -> void:
	item_name = "石头人"
	set_size(Size.MEDIUM)
	set_tags([&"Damage", &"Slow"])
	use_rings = 63
	base_attributes = {
		&"cooldown_max": 4.0,
		&"damage": 25.0,
	}
	emotion_ranges = {
		&"cooldown": Vector2(5, 2.5),
		&"damage": Vector2(15, 45),
	}
	set_tooltip("""( {cooldown} 秒 )
> 震击周围所有怪物，造成 {damage} 点伤害并施加 {sluggish_duration} 秒迟缓""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.GroundSlam"]


func tooltip_vars(_preview: Variant) -> Dictionary:
	return {&"sluggish_duration": SLUGGISH_DURATION}


func on_use(ctx: SoulCombatCtx) -> void:
	var enemies := ctx.all_enemies()
	ctx.deal_damage(enemies, ctx.attr(&"damage"), &"Cue.Combat.GroundSlam")
	ctx.apply_sluggish(enemies, SLUGGISH_DURATION)
