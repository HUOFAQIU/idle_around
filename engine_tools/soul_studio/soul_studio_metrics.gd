@tool
extends RefCounted


static func simulate_values(soul: SoulData, ratio: float) -> Dictionary:
	var t := clampf(ratio, 0.0, 1.0)
	var skill := soul.skill if soul != null else null
	var cooldown := skill.cooldown_seconds if skill != null else 0.0
	var cast_times := skill.cast_times if skill != null else 1
	var damage := _first_damage(skill)
	var damage_per_soul := _first_bonus_per_soul(skill)
	var shield := _first_shield(skill)
	var heal := _first_heal(skill)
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
		"max_range": max_range,
		"cells": cells,
		"dps": dps,
		"dps_per_cell": dps_per_cell,
		"shield_per_cell_sec": shield_per_sec / float(cells),
		"poison": _range_value(soul, &"poison", t, _first_status_mag(skill)),
		"burn": _range_value(soul, &"burn", t, _first_status_mag(skill)),
		"regen": _range_value(soul, &"regen", t, _first_status_mag(skill)),
		"haste": _range_value(soul, &"haste", t, _first_soul_step_field(skill, &"haste_duration")),
		"slow": _range_value(soul, &"slow", t, _first_soul_step_field(skill, &"slow_duration")),
		"freeze": _range_value(soul, &"freeze", t, _first_soul_step_field(skill, &"freeze_duration")),
		"charge": _range_value(soul, &"charge", t, _first_soul_step_field(skill, &"charge_duration")),
	}


static func format_preview_tooltip(soul: SoulData, values: Dictionary) -> String:
	if soul == null or soul.tooltip_blocks.is_empty():
		return "（暂无 tooltip_blocks 文案）"
	var text := "\n\n".join(soul.tooltip_blocks)
	var replacements := {
		"{cooldown}": "%.1f" % float(values.get("cooldown", 0.0)),
		"{damage}": "%.0f" % float(values.get("damage", 0.0)),
		"{damage_per_soul}": "%.0f" % float(values.get("damage_per_soul", 0.0)),
		"{cast_times}": str(int(values.get("cast_times", 1))),
		"{shield}": "%.0f" % float(values.get("shield", 0.0)),
		"{heal}": "%.0f" % float(values.get("heal", 0.0)),
		"{poison}": "%.0f" % float(values.get("poison", 0.0)),
		"{burn}": "%.0f" % float(values.get("burn", 0.0)),
		"{regen}": "%.0f" % float(values.get("regen", 0.0)),
		"{haste}": "%.1f" % float(values.get("haste", 0.0)),
		"{slow}": "%.1f" % float(values.get("slow", 0.0)),
		"{freeze}": "%.1f" % float(values.get("freeze", 0.0)),
		"{charge}": "%.1f" % float(values.get("charge", 0.0)),
		"{range}": "%.0f" % float(values.get("max_range", 0.0)),
	}
	for key in replacements:
		text = text.replace(key, String(replacements[key]))
	return text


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


static func _first_damage(skill: SkillDefinition) -> float:
	if skill == null:
		return 0.0
	for step in skill.steps:
		if step is UnitSkillStep:
			for eff in (step as UnitSkillStep).effects:
				if eff == null:
					continue
				for exec in eff.executions:
					if exec is SoulDamageExecution:
						return (exec as SoulDamageExecution).base_damage
					if exec is PoisonDamageExecution:
						return (exec as PoisonDamageExecution).base_damage
	return 0.0


static func _first_bonus_per_soul(skill: SkillDefinition) -> float:
	if skill == null:
		return 0.0
	for step in skill.steps:
		if step is UnitSkillStep:
			for eff in (step as UnitSkillStep).effects:
				if eff == null:
					continue
				for exec in eff.executions:
					if exec is SoulDamageExecution:
						return (exec as SoulDamageExecution).bonus_per_matching_soul
	return 0.0


static func _first_shield(skill: SkillDefinition) -> float:
	if skill == null:
		return 0.0
	for step in skill.steps:
		if step is UnitSkillStep:
			for eff in (step as UnitSkillStep).effects:
				if eff == null:
					continue
				for exec in eff.executions:
					if exec is ShieldExecution:
						return (exec as ShieldExecution).base_shield
	for eff in skill.self_effects:
		if eff == null:
			continue
		for exec in eff.executions:
			if exec is ShieldExecution:
				return (exec as ShieldExecution).base_shield
	return 0.0


static func _first_heal(skill: SkillDefinition) -> float:
	if skill == null:
		return 0.0
	for step in skill.steps:
		if step is UnitSkillStep:
			for eff in (step as UnitSkillStep).effects:
				if eff == null:
					continue
				for exec in eff.executions:
					if exec is HealExecution:
						return (exec as HealExecution).base_heal
	return 0.0


static func _first_status_mag(skill: SkillDefinition) -> float:
	if skill == null:
		return 0.0
	for step in skill.steps:
		if step is UnitSkillStep:
			var mag := (step as UnitSkillStep).status_magnitude
			if mag > 0.0:
				return mag
	return 0.0


static func _first_soul_step_field(skill: SkillDefinition, prop: StringName) -> float:
	if skill == null:
		return 0.0
	for step in skill.steps:
		if step is SoulSkillStep:
			var val := float(step.get(prop))
			if val > 0.0:
				return val
	return 0.0


static func _max_range(soul: SoulData) -> float:
	if soul == null:
		return 0.0
	var max_r := 0.0
	for trigger in soul.triggers:
		if trigger != null:
			max_r = maxf(max_r, trigger.max_range)
	if soul.skill != null:
		for step in soul.skill.steps:
			if step is UnitSkillStep:
				var unit_step := step as UnitSkillStep
				if unit_step.target_rule != null:
					var raw_range: Variant = unit_step.target_rule.get("max_range")
					if raw_range is float or raw_range is int:
						max_r = maxf(max_r, float(raw_range))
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

	var crit := soul.skill.crit_chance * 100.0 if soul.skill != null else 0.0
	lines.append("暴击率，%s %%" % TooltipText.format_number(crit))
	lines.append("攻击距离，%s" % TooltipText.format_number(float(values.get("max_range", 0.0))))
	lines.append(TooltipText.SEPARATOR)

	var blocks_text := format_preview_tooltip(soul, values)
	var block_list := blocks_text.split("

")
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
	var title_bb := "[font_size=24][u]%s[/u][/font_size]
" % title
	return title_bb + TooltipText.to_bbcode("
".join(lines))
