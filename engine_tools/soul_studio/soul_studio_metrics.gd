@tool
extends RefCounted


static func simulate_values(soul: SoulData, ratio: float) -> Dictionary:
	var t := clampf(ratio, 0.0, 1.0)
	var base: Dictionary = soul.base_attributes if soul != null else {}
	var cooldown := _base_num(base, SoulAttrKeys.COOLDOWN_MAX, 0.0)
	var cast_times := maxi(int(round(_base_num(base, SoulAttrKeys.MULTICAST, 1.0))), 1)
	var damage := _base_num(base, SoulAttrKeys.DAMAGE, 0.0)
	var damage_per_soul := _first_bonus_per_soul(soul)
	var shield := _base_num(base, SoulAttrKeys.SHIELD, 0.0)
	var heal := _base_num(base, SoulAttrKeys.HEAL, 0.0)
	var crit := _base_num(base, SoulAttrKeys.CRIT_CHANCE, 0.0)
	var max_range := _max_range(soul)

	var cd_range := _range_of(soul, &"cooldown")
	if cd_range != Vector2.INF:
		cooldown = lerpf(cd_range.x, cd_range.y, t)

	var cast_range := _range_of(soul, &"cast_times")
	if cast_range != Vector2.INF:
		cast_times = maxi(int(round(lerpf(cast_range.x, cast_range.y, t))), 1)

	var dmg_range := _range_of(soul, &"damage")
	if dmg_range != Vector2.INF:
		damage = floorf(lerpf(dmg_range.x, dmg_range.y, t))

	var shield_range := _range_of(soul, &"shield")
	if shield_range != Vector2.INF:
		shield = floorf(lerpf(shield_range.x, shield_range.y, t))

	var heal_range := _range_of(soul, &"heal")
	if heal_range != Vector2.INF:
		heal = floorf(lerpf(heal_range.x, heal_range.y, t))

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
		"max_range": max_range,
		"cells": cells,
		"dps": dps,
		"dps_per_cell": dps_per_cell,
		"shield_per_cell_sec": shield_per_sec / float(cells),
		"poison": _range_value(soul, &"poison", t, _base_num(base, SoulAttrKeys.POISON, 0.0)),
		"burn": _range_value(soul, &"burn", t, _base_num(base, SoulAttrKeys.BURN, 0.0)),
		"regen": _range_value(soul, &"regen", t, _base_num(base, SoulAttrKeys.REGEN, 0.0)),
		"haste": _range_value(soul, &"haste", t, _base_num(base, SoulAttrKeys.HASTE, 0.0)),
		"slow": _range_value(soul, &"slow", t, _base_num(base, SoulAttrKeys.SLOW, 0.0)),
		"freeze": _range_value(soul, &"freeze", t, _base_num(base, SoulAttrKeys.FREEZE, 0.0)),
		"charge": _range_value(soul, &"charge", t, _base_num(base, SoulAttrKeys.CHARGE, 0.0)),
		"effect_duration": _base_num(base, SoulAttrKeys.SLUGGISH, _base_num(base, SoulAttrKeys.SWIFT, 0.0)),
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
		"{range}": TooltipText.format_number(float(values.get("max_range", 0.0))),
		"{effect_duration}": TooltipText.format_number(float(values.get("effect_duration", 0.0))),
	}
	for key in replacements:
		text = text.replace(key, String(replacements[key]))
	return text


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


static func _max_range(soul: SoulData) -> float:
	if soul == null:
		return 0.0
	var max_r := _base_num(soul.base_attributes, SoulAttrKeys.RANGE, 0.0)
	for ab in soul.abilities:
		if ab == null:
			continue
		var ab_r: Variant = ab.get("max_range")
		if ab_r is float or ab_r is int:
			max_r = maxf(max_r, float(ab_r))
		var actions: Variant = ab.get("actions")
		if actions is Array:
			for act in actions:
				if act is Object:
					var act_r: Variant = (act as Object).get("max_range")
					if act_r is float or act_r is int:
						max_r = maxf(max_r, float(act_r))
	return max_r


static func build_tooltip_bbcode(
	soul: SoulData,
	values: Dictionary,
	ratio: float,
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

	lines.append("暴击率，%s %%" % TooltipText.format_number(float(values.get("crit", 0.0))))
	lines.append("攻击距离，%s" % TooltipText.format_number(float(values.get("max_range", 0.0))))
	lines.append(TooltipText.SEPARATOR)

	var blocks_text := format_preview_tooltip(soul, values)
	var block_list := blocks_text.split("\n\n")
	for i in range(block_list.size()):
		if i > 0:
			lines.append(TooltipText.SEPARATOR)
		lines.append(block_list[i])

	var emo_ids := SoulEmotion.ordered_ids(soul.emotion_ranges)
	if not emo_ids.is_empty():
		lines.append(TooltipText.SEPARATOR)
		lines.append("情绪（模拟 %d%%）" % int(round(clampf(ratio, 0.0, 1.0) * 100.0)))
		for emo_id in emo_ids:
			var r := _range_of(soul, emo_id)
			if r == Vector2.INF:
				continue
			var sim_v := lerpf(r.x, r.y, clampf(ratio, 0.0, 1.0))
			var label := SoulEmotion.display_name(emo_id)
			lines.append("%s  %s  (%s ~ %s)" % [
				label,
				TooltipText.format_number(sim_v),
				TooltipText.format_number(r.x),
				TooltipText.format_number(r.y),
			])
	lines.append(TooltipText.SEPARATOR)

	var title := TooltipText.escape_bbcode(soul.item_name)
	var title_bb := "[font_size=24][u]%s[/u][/font_size]\n" % title
	return title_bb + TooltipText.to_bbcode("\n".join(lines))
