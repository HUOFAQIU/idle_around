@tool
extends RefCounted

const MAX_EMOTION_TOTAL: int = 100


static func declared_emotion_ids(soul: SoulData) -> Array[StringName]:
	var result: Array[StringName] = []
	if soul == null:
		return result
	for emo_id in SoulEmotion.ordered_ids(soul.emotion_ranges):
		if _range_of(soul, emo_id) != Vector2.INF:
			result.append(emo_id)
	return result


static func default_emotion_shares(emo_ids: Array[StringName]) -> Dictionary:
	var shares: Dictionary = {}
	var count := emo_ids.size()
	if count <= 0:
		return shares
	var base := int(floorf(float(MAX_EMOTION_TOTAL) / float(count)))
	var rem := MAX_EMOTION_TOTAL - base * count
	for i in range(count):
		shares[emo_ids[i]] = base + (1 if i < rem else 0)
	return shares


static func sync_emotion_shares(
		current: Dictionary, emo_ids: Array[StringName]
) -> Dictionary:
	var next: Dictionary = {}
	var total: int = 0
	for emo_id in emo_ids:
		var val := share_of(current, emo_id)
		next[emo_id] = val
		total += val
	if total > MAX_EMOTION_TOTAL:
		_deduct_excess(next, emo_ids, &"", total - MAX_EMOTION_TOTAL)
	return next


static func set_emotion_share(
		current: Dictionary,
		emo_ids: Array[StringName],
		changed_id: StringName,
		target_value: int
) -> Dictionary:
	var target := clampi(target_value, 0, MAX_EMOTION_TOTAL)
	var next: Dictionary = {}
	var total: int = 0
	for emo_id in emo_ids:
		var val := target if emo_id == changed_id else share_of(current, emo_id)
		next[emo_id] = val
		total += val
	if total > MAX_EMOTION_TOTAL:
		_deduct_excess(next, emo_ids, changed_id, total - MAX_EMOTION_TOTAL)
	return next


static func share_of(emotion_shares: Dictionary, emo_id: StringName) -> int:
	return clampi(int(SoulEmotion.dict_get(emotion_shares, emo_id, 0)), 0, MAX_EMOTION_TOTAL)


static func total_share(emotion_shares: Dictionary, emo_ids: Array[StringName]) -> int:
	var total: int = 0
	for emo_id in emo_ids:
		total += share_of(emotion_shares, emo_id)
	return total


static func simulated_emotion_value(
		soul: SoulData, emo_id: StringName, emotion_shares: Dictionary
) -> float:
	var r := _range_of(soul, emo_id)
	if r == Vector2.INF:
		return 0.0
	if emo_id == SoulEmotion.CAST_TIMES or (soul != null and soul.stepped_emotions().has(emo_id)):
		return float(SoulEmotionValues.stepped_value_for_share(r, share_of(emotion_shares, emo_id)))
	return lerpf(r.x, r.y, float(share_of(emotion_shares, emo_id)) / float(MAX_EMOTION_TOTAL))


static func simulate_values(soul: SoulData, emotion_shares: Dictionary) -> Dictionary:
	if soul == null:
		return {
			"cooldown": 0.0,
			"cast_times": 1,
			"damage": 0.0,
			"use_ring_mask": 0,
			"use_ring_label": "无限",
			"cells": 1,
			"dps": 0.0,
			"dps_per_cell": 0.0,
			"preview": SoulPreview.new(),
			"sim_soul": null,
		}
	var sim := soul.make_instance() as SoulData
	sim.emotions = emotion_shares.duplicate()
	var preview := SoulPreview.base_for(sim)
	var cooldown := preview.value(SoulAttrKeys.COOLDOWN_MAX, 0.0)
	var cast_times := maxi(preview.attributes.get_int(SoulAttrKeys.MULTICAST, 1), 1)
	var damage := preview.total_damage()
	var cells := maxi(sim.columns * sim.rows, 1)
	var total_dmg := damage * float(cast_times)
	var dps := total_dmg / cooldown if cooldown > 0.001 else 0.0
	return {
		"cooldown": cooldown,
		"cast_times": cast_times,
		"damage": damage,
		"use_ring_mask": sim.use_ring_mask(),
		"use_ring_label": sim.use_ring_label(),
		"cells": cells,
		"dps": dps,
		"dps_per_cell": dps / float(cells),
		"preview": preview,
		"sim_soul": sim,
	}


static func build_tooltip_bbcode(
		soul: SoulData,
		values: Dictionary,
		emotion_shares: Dictionary,
		_size_tag: StringName,
		is_rolled: bool = false
) -> String:
	var sim_soul := values.get("sim_soul", soul) as SoulData
	if sim_soul == null:
		return ""
	var preview := values.get("preview", null) as SoulPreview
	var title := TooltipText.escape_bbcode(sim_soul.item_name)
	var title_bb := "[font_size=24][u]%s[/u][/font_size]\n" % title
	var body_bb := SoulTooltip.build(sim_soul, TooltipText.Format.BBCODE, preview)
	var emo_ids := declared_emotion_ids(sim_soul)
	if emo_ids.is_empty():
		return title_bb + body_bb
	var used := total_share(emotion_shares, emo_ids)
	if is_rolled:
		var total_all: int = 0
		for raw_k in emotion_shares:
			total_all += maxi(int(emotion_shares[raw_k]), 0)
		var rolled_note := (
				"\n[color=#8fa3bf]模拟掉落（%s · 已配 %d%% / 杂情绪 %d%%）[/color]"
				% [SoulEmotion.rarity_name(SoulEmotion.DEFAULT_RARITY), used, maxi(total_all - used, 0)]
		)
		return title_bb + body_bb + rolled_note
	var free := maxi(MAX_EMOTION_TOTAL - used, 0)
	var note := "\n[color=#8fa3bf]情绪分配模拟：%d%% / 剩余 %d%%[/color]" % [used, free]
	return title_bb + body_bb + note


static func _deduct_excess(
		shares: Dictionary,
		emo_ids: Array[StringName],
		excluded_id: StringName,
		excess: int
) -> void:
	var remaining := excess
	if remaining <= 0:
		return
	var others: Array[StringName] = []
	var others_sum: int = 0
	for emo_id in emo_ids:
		if emo_id == excluded_id:
			continue
		var cur := int(shares.get(emo_id, 0))
		if cur > 0:
			others.append(emo_id)
			others_sum += cur
	if others_sum <= remaining:
		for emo_id in others:
			shares[emo_id] = 0
		return

	var leftover := remaining
	var fracs: Dictionary = {}
	for emo_id in others:
		var cur := int(shares[emo_id])
		var exact := float(cur) * float(remaining) / float(others_sum)
		var cut := mini(int(floorf(exact)), cur)
		shares[emo_id] = cur - cut
		leftover -= cut
		fracs[emo_id] = exact - float(cut)

	_deduct_remainder(shares, others, fracs, leftover)


static func _deduct_remainder(
		shares: Dictionary,
		others: Array[StringName],
		fracs: Dictionary,
		leftover: int
) -> void:
	while leftover > 0:
		var best_id: StringName = &""
		var best_frac: float = -1.0
		var best_val: int = -1
		for emo_id in others:
			var cur := int(shares[emo_id])
			if cur <= 0:
				continue
			var f := float(fracs.get(emo_id, 0.0))
			if f > best_frac + 0.000001 or (absf(f - best_frac) <= 0.000001 and cur > best_val):
				best_id = emo_id
				best_frac = f
				best_val = cur
		if best_id == &"":
			break
		shares[best_id] = int(shares[best_id]) - 1
		fracs[best_id] = -1.0
		leftover -= 1


static func _range_of(soul: SoulData, emo_id: StringName) -> Vector2:
	if soul == null:
		return Vector2.INF
	var raw: Variant = SoulEmotion.dict_get(soul.emotion_ranges, emo_id, null)
	return raw as Vector2 if raw is Vector2 else Vector2.INF
