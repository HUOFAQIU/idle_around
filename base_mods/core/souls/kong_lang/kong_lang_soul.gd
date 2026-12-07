extends SoulData

const BONUS_PER_WOLF: float = 20.0


func _configure() -> void:
	item_name = "恐狼"
	set_size(Size.LARGE)
	set_types([&"Wolf", &"Animal"])
	set_tags([&"Damage", &"DamageReference"])
	use_rings = 7
	base_attributes = {
		&"cooldown_max": 6.0,
		&"damage": 30.0,
		&"multicast": 2.0,
	}
	emotion_ranges = {
		&"cast_times": Vector2(2, 4),
		&"cooldown": Vector2(4, 1),
		&"damage": Vector2(10, 100),
	}
	set_tooltip("""( {cooldown} 秒 )
> 对血量百分比最低的怪物造成 {damage} 点伤害
> 多重触发: {cast_times}
---
- 每有一个狼，此魂灵 +{damage_per_soul} 点伤害""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.ClawSlash"]


func tooltip_vars(_preview: Variant) -> Dictionary:
	return {&"damage_per_soul": BONUS_PER_WOLF}


func compute_derived(ctx: SoulAuraCtx) -> void:
	ctx.set_var(&"damage_per_soul", BONUS_PER_WOLF)
	ctx.add_derived(&"damage", BONUS_PER_WOLF * float(ctx.count_type(&"Wolf")))


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.deal_damage(ctx.lowest_hp_enemy(), ctx.attr(&"damage"), &"Cue.Combat.ClawSlash")
