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
	var total := 0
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
	var total := 0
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
	var total := 0
	for emo_id in emo_ids:
		total += share_of(emotion_shares, emo_id)
	return total


static func simulated_emotion_value(
	soul: SoulData, emo_id: StringName, emotion_shares: Dictionary
) -> float:
	var r := _range_of(soul, emo_id)
	if r == Vector2.INF:
		return 0.0
	return lerpf(r.x, r.y, _share_ratio(emotion_shares, emo_id))


static func simulate_values(soul: SoulData, emotion_shares: Dictionary) -> Dictionary:
	var base: Dictionary = soul.base_attributes if soul != null else {}
	var cooldown := _base_num(base, SoulAttrKeys.COOLDOWN_MAX, 0.0)
	var cast_times := maxi(int(round(_base_num(base, SoulAttrKeys.MULTICAST, 1.0))), 1)
	var damage := _base_num(base, SoulAttrKeys.DAMAGE, 0.0)
	var damage_per_soul := _first_bonus_per_soul(soul)
	var shield := _base_num(base, SoulAttrKeys.SHIELD, 0.0)
	var heal := _base_num(base, SoulAttrKeys.HEAL, 0.0)
	var crit := _range_value(
		soul,
		&"crit_chance",
		_share_ratio(emotion_shares, &"crit_chance"),
		_base_num(base, SoulAttrKeys.CRIT_CHANCE, 0.0)
	)
	var use_ring_mask := soul.use_ring_mask() if soul != null else 0
	var use_ring_label := soul.use_ring_label() if soul != null else "无限"

	var cd_range := _range_of(soul, &"cooldown")
	if cd_range != Vector2.INF:
		cooldown = lerpf(cd_range.x, cd_range.y, _share_ratio(emotion_shares, &"cooldown"))

	var cast_range := _range_of(soul, &"cast_times")
	if cast_range != Vector2.INF:
		var cast_val := lerpf(
			cast_range.x, cast_range.y, _share_ratio(emotion_shares, &"cast_times")
		)
		cast_times = maxi(int(round(cast_val)), 1)

	var dmg_range := _range_of(soul, &"damage")
	if dmg_range != Vector2.INF:
		damage = floorf(lerpf(dmg_range.x, dmg_range.y, _share_ratio(emotion_shares, &"damage")))

	var shield_range := _range_of(soul, &"shield")
	if shield_range != Vector2.INF:
		shield = floorf(
			lerpf(shield_range.x, shield_range.y, _share_ratio(emotion_shares, &"shield"))
		)

	var heal_range := _range_of(soul, &"heal")
	if heal_range != Vector2.INF:
		heal = floorf(lerpf(heal_range.x, heal_range.y, _share_ratio(emotion_shares, &"heal")))

	var effect_duration := _base_num(
		base, SoulAttrKeys.SLUGGISH, _base_num(base, SoulAttrKeys.SWIFT, 0.0)
	)
	if _range_of(soul, &"sluggish") != Vector2.INF:
		effect_duration = _range_value(
			soul, &"sluggish", _share_ratio(emotion_shares, &"sluggish"), effect_duration
		)
	elif _range_of(soul, &"swift") != Vector2.INF:
		effect_duration = _range_value(
			soul, &"swift", _share_ratio(emotion_shares, &"swift"), effect_duration
		)

	var cells := maxi(soul.columns * soul.rows, 1) if soul != null else 1
	var total_dmg := damage * float(maxi(cast_times, 1))
	var dps := total_dmg / cooldown if cooldown > 0.001 else 0.0
	var dps_per_cell := dps / float(cells)
	var shield_per_sec := (shield * float(maxi(cast_times, 1))) / cooldown if cooldown > 0.001 else 0.0

	return {
		"cooldown": cooldown,
		"cast_times": cast_times,
		"damage": damage,
		"damage_per_soul": damage_per_soul,
		"shield": shield,
		"heal": heal,
		"crit": crit,
		"use_ring_mask": use_ring_mask,
		"use_ring_label": use_ring_label,
		"cells": cells,
		"dps": dps,
		"dps_per_cell": dps_per_cell,
		"shield_per_cell_sec": shield_per_sec / float(cells),
		"poison": _range_value(
			soul, &"poison", _share_ratio(emotion_shares, &"poison"),
			_base_num(base, SoulAttrKeys.POISON, 0.0)
		),
		"burn": _range_value(
			soul, &"burn", _share_ratio(emotion_shares, &"burn"),
			_base_num(base, SoulAttrKeys.BURN, 0.0)
		),
		"regen": _range_value(
			soul, &"regen", _share_ratio(emotion_shares, &"regen"),
			_base_num(base, SoulAttrKeys.REGEN, 0.0)
		),
		"haste": _range_value(
			soul, &"haste", _share_ratio(emotion_shares, &"haste"),
			_base_num(base, SoulAttrKeys.HASTE, 0.0)
		),
		"slow": _range_value(
			soul, &"slow", _share_ratio(emotion_shares, &"slow"),
			_base_num(base, SoulAttrKeys.SLOW, 0.0)
		),
		"freeze": _range_value(
			soul, &"freeze", _share_ratio(emotion_shares, &"freeze"),
			_base_num(base, SoulAttrKeys.FREEZE, 0.0)
		),
		"charge": _range_value(
			soul, &"charge", _share_ratio(emotion_shares, &"charge"),
			_base_num(base, SoulAttrKeys.CHARGE, 0.0)
		),
		"max_health": _range_value(
			soul, &"max_health", _share_ratio(emotion_shares, &"max_health"),
			_base_num(base, SoulAttrKeys.MAX_HEALTH, 0.0)
		),
		"effect_duration": effect_duration,
	}


static func format_preview_tooltip(soul: SoulData, values: Dictionary) -> String:
	if soul == null or soul.tooltip_blocks.is_empty():
		return "（暂无 tooltip_blocks 文案）"
	var text := "\n\n".join(soul.tooltip_blocks)
	var replacements := {
		"{cooldown}": TooltipText.format_number(float(values.get("cooldown", 0.0))),
		"{damage}": TooltipText.format_number(float(values.get("damage", 0.0))),
		"{damage_per_soul}": TooltipText.format_number(float(values.get("damage_per_soul", 0.0))),
		"{cast_times}": str(int(values.get("cast_times", 1))),
		"{shield}": TooltipText.format_number(float(values.get("shield", 0.0))),
		"{heal}": TooltipText.format_number(float(values.get("heal", 0.0))),
		"{poison}": TooltipText.format_number(float(values.get("poison", 0.0))),
		"{burn}": TooltipText.format_number(float(values.get("burn", 0.0))),
		"{regen}": TooltipText.format_number(float(values.get("regen", 0.0))),
		"{haste}": TooltipText.format_number(float(values.get("haste", 0.0))),
		"{slow}": TooltipText.format_number(float(values.get("slow", 0.0))),
		"{freeze}": TooltipText.format_number(float(values.get("freeze", 0.0))),
		"{charge}": TooltipText.format_number(float(values.get("charge", 0.0))),
		"{use_range}": String(values.get("use_ring_label", "无限")),
		"{effect_duration}": TooltipText.format_number(float(values.get("effect_duration", 0.0))),
	}
	for key in replacements:
		text = text.replace(key, String(replacements[key]))
	return text


static func build_tooltip_bbcode(
	soul: SoulData,
	values: Dictionary,
	emotion_shares: Dictionary,
	size_tag: StringName
) -> String:
	if soul == null:
		return ""
	var lines := PackedStringArray()
	var header_parts := PackedStringArray()
	if not size_tag.is_empty():
		header_parts.append("[%s]" % SoulText.size_name(size_tag))
	for soul_type in soul.types:
		header_parts.append("[%s]" % SoulText.type_name(soul_type))
	if not header_parts.is_empty():
		lines.append("".join(header_parts))
		lines.append("")

	var crit_val := float(values.get("crit", 0.0))
	if crit_val > 0.0:
		lines.append("暴击率：%s %%" % TooltipText.format_number(crit_val))
	lines.append("使用范围：%s" % String(values.get("use_ring_label", "无限")))
	lines.append(TooltipText.SEPARATOR)

	var blocks_text := format_preview_tooltip(soul, values)
	var block_list := blocks_text.split("\n\n")
	for i in range(block_list.size()):
		if i > 0:
			lines.append(TooltipText.SEPARATOR)
		lines.append(block_list[i])

	var emo_ids := declared_emotion_ids(soul)
	if not emo_ids.is_empty():
		var used := total_share(emotion_shares, emo_ids)
		var free := maxi(MAX_EMOTION_TOTAL - used, 0)
		lines.append(TooltipText.SEPARATOR)
		lines.append("情绪（模拟 · 已分配 %d%% / 剩余 %d%%）" % [used, free])
		for emo_id in emo_ids:
			var r := _range_of(soul, emo_id)
			if r == Vector2.INF:
				continue
			var pct := share_of(emotion_shares, emo_id)
			var sim_v := lerpf(r.x, r.y, float(pct) / float(MAX_EMOTION_TOTAL))
			var label := SoulEmotion.display_name(emo_id)
			lines.append("%s  %d%% → %s  (%s ~ %s)" % [
				label,
				pct,
				TooltipText.format_number(sim_v),
				TooltipText.format_number(r.x),
				TooltipText.format_number(r.y),
			])
	lines.append(TooltipText.SEPARATOR)

	var title := TooltipText.escape_bbcode(soul.item_name)
	var title_bb := "[font_size=24][u]%s[/u][/font_size]\n" % title
	return title_bb + TooltipText.to_bbcode("\n".join(lines))


static func _share_ratio(emotion_shares: Dictionary, emo_id: StringName) -> float:
	return float(share_of(emotion_shares, emo_id)) / float(MAX_EMOTION_TOTAL)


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
	var others_sum := 0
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

	while leftover > 0:
		var best_id: StringName = &""
		var best_frac := -1.0
		var best_val := -1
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


static func _base_num(base: Dictionary, key: StringName, fallback: float) -> float:
	if base.has(key):
		return float(base[key])
	var text := String(key)
	if base.has(text):
		return float(base[text])
	return fallback


static func _range_of(soul: SoulData, emo_id: StringName) -> Vector2:
	if soul == null:
		return Vector2.INF
	var raw: Variant = SoulEmotion.dict_get(soul.emotion_ranges, emo_id, null)
	return raw as Vector2 if raw is Vector2 else Vector2.INF


static func _range_value(soul: SoulData, emo_id: StringName, t: float, fallback: float) -> float:
	var r := _range_of(soul, emo_id)
	if r == Vector2.INF:
		return fallback
	return lerpf(r.x, r.y, t)


static func _first_bonus_per_soul(soul: SoulData) -> float:
	if soul == null:
		return 0.0
	for aura in soul.auras:
		if aura == null:
			continue
		if (
			int(aura.get("op")) == SoulAura.Op.DERIVED
			and int(aura.get("derived_source")) == SoulAura.DerivedSource.BOARD_COUNT
			and StringName(aura.get("target_attr")) == SoulAttrKeys.DAMAGE
		):
			return float(aura.get("value"))
	return 0.0
