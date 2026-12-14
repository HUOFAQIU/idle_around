extends SoulData

const LINE_HALF_WIDTH: float = 24.0
const FREEZE_DURATION: float = 0.5


func _configure() -> void:
	item_name = "冰叉戟"
	set_size(Size.MEDIUM)
	set_types([&"Weapon"])
	set_tags([&"Damage", &"Freeze"])
	use_rings = 15
	base_attributes = {
		&"cooldown_max": 5.0,
		&"damage": 20.0,
		&"freeze": 10.0,
	}
	emotion_ranges = {
		&"cooldown": Vector2(5, 1),
		&"freeze": Vector2(10, 5),
		&"damage": Vector2(20, 50),
	}
	set_tooltip("""( {cooldown} 秒 )
> 对直线上的怪物造成 {damage} 点伤害
> 冻结命中的第一个敌人 {freeze_duration} 秒
---
- 触发冻结累计 {freeze} 次时，使用该魂灵""")


func stepped_emotions() -> Array[StringName]:
	return [&"freeze"]


func declared_cues() -> Array[StringName]:
	return [&"Cue.Combat.TridentThrust"]


func tooltip_vars(_preview: Variant) -> Dictionary:
	return {&"freeze_duration": FREEZE_DURATION}


func on_use(ctx: SoulCombatCtx) -> void:
	var targets := ctx.line_enemies(LINE_HALF_WIDTH)
	if targets.is_empty():
		return
	ctx.deal_damage(targets, ctx.attr(&"damage"), &"Cue.Combat.TridentThrust")
	ctx.freeze_unit(targets[0], FREEZE_DURATION)


func event_hooks() -> Array[Dictionary]:
	return [{
		"name": "寒霜共鸣",
		"events": [SoulEvents.FREEZE_APPLIED],
		"respect_ring": false,
		"handler": _on_freeze_applied,
	},]


func _on_freeze_applied(ctx: SoulCombatCtx) -> void:
	if ctx.source_runtime == null:
		return
	var threshold := maxi(ctx.attr_int(&"freeze", 10), 1)
	var count := int(ctx.source_runtime.counters.get("freeze_accum", 0)) + 1
	if count >= threshold:
		ctx.source_runtime.counters["freeze_accum"] = count - threshold
		ctx.use_self_soul()
	else:
		ctx.source_runtime.counters["freeze_accum"] = count
