extends SoulData


func _configure() -> void:
	item_name = "绳索"
	set_size(Size.SMALL)
	set_tags([&"Slow"])
	use_rings = 63
	base_attributes = {
		&"cooldown_max": 4.0,
		&"sluggish": 2.0,
	}
	set_tooltip("""( {cooldown} 秒 )
> 迟缓血量百分比最低的怪物 {sluggish} 秒""")


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.Snare"]


func on_use(ctx: SoulCombatCtx) -> void:
	ctx.apply_sluggish(ctx.lowest_hp_enemy(), ctx.attr(&"sluggish"), &"Cue.Combat.Snare")
