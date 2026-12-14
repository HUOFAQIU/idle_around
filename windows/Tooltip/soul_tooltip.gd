class_name SoulTooltip
extends RefCounted


static func build(
		soul: SoulData,
		format: TooltipText.Format = TooltipText.Format.PLAIN,
		preview: SoulPreview = null
) -> String:
	if soul == null:
		return TooltipText.EMPTY_TEXT

	var resolved := preview if preview != null else SoulPreview.base_for(soul)
	var blocks := _collect_blocks(soul, resolved)
	if blocks.is_empty():
		blocks.append(TooltipText.EMPTY_TEXT)

	var lines := PackedStringArray()
	var header := _header_line(soul)
	if not header.is_empty():
		lines.append(header)
		lines.append("")
	var crit := resolved.value(SoulAttrKeys.CRIT_CHANCE, 0.0)
	if crit > 0.0:
		lines.append("暴击率：%s %%" % TooltipText.format_number(crit))
	lines.append("使用范围：%s" % soul.use_ring_label())
	lines.append(TooltipText.SEPARATOR)
	for i in blocks.size():
		if i > 0:
			lines.append(TooltipText.SEPARATOR)
		lines.append(blocks[i])
	var emotions := _emotion_lines(soul)
	if not emotions.is_empty():
		lines.append(TooltipText.SEPARATOR)
		lines.append_array(emotions)
	lines.append(TooltipText.SEPARATOR)
	var body := "\n".join(lines)
	return TooltipText.render(body, format)


static func _collect_blocks(soul: SoulData, preview: SoulPreview) -> PackedStringArray:
	var blocks := PackedStringArray()
	for block in soul.tooltip_blocks:
		if block.is_empty():
			continue
		blocks.append(_replace_placeholders(block, soul, preview))
	return blocks


static func _replace_placeholders(block: String, soul: SoulData, preview: SoulPreview) -> String:
	var out := block
	out = out.replace("{cooldown}", TooltipText.format_number(preview.value(SoulAttrKeys.COOLDOWN_MAX, 0.0)))
	out = out.replace("{cast_times}", str(maxi(preview.attributes.get_int(SoulAttrKeys.MULTICAST, 1), 1)))
	out = out.replace("{use_range}", soul.use_ring_label())
	for key in SoulAttrKeys.ALL_KEYS:
		var token := "{%s}" % String(key)
		if not out.contains(token):
			continue
		if key == SoulAttrKeys.DAMAGE:
			out = out.replace(token, _damage_text(preview))
		else:
			out = out.replace(token, TooltipText.format_number(preview.value(key, 0.0)))
	for raw_k in preview.vars:
		var token := "{%s}" % String(raw_k)
		if not out.contains(token):
			continue
		var val: Variant = preview.vars[raw_k]
		var formatted := (
				TooltipText.format_number(float(val))
				if (val is float or val is int)
				else String(val)
		)
		out = out.replace(token, formatted)
	return out


static func _damage_text(preview: SoulPreview) -> String:
	if preview == null or not preview.has_damage():
		return "0"
	var text := TooltipText.format_number(preview.total_damage())
	return "*%s" % text if preview.is_dynamic else text


static func _header_line(soul: SoulData) -> String:
	var labels := PackedStringArray()
	var size_tag := soul.size_tag()
	if not size_tag.is_empty():
		labels.append("[%s]" % SoulText.size_name(size_tag))
	for soul_type in soul.types:
		labels.append("[%s]" % SoulText.type_name(soul_type))
	return "".join(labels)


static func _emotion_lines(soul: SoulData) -> PackedStringArray:
	var lines := PackedStringArray()
	var ids := SoulEmotion.ordered_ids(soul.emotions)
	if ids.is_empty():
		return lines
	var labels := PackedStringArray()
	var values := PackedStringArray()
	var label_columns: int = 0
	var value_columns: int = 0
	for id in ids:
		var label := SoulEmotion.display_name(id)
		var prefix := (
				TooltipText.ACTIVE_PREFIX
				if SoulEmotionValues.declared(soul, id)
				else TooltipText.INACTIVE_PREFIX
		)
		label = prefix + label
		var value := "%d%%" % SoulEmotionValues.share(soul, id)
		labels.append(label)
		values.append(value)
		label_columns = maxi(label_columns, TerminalWidth.text_columns(label))
		value_columns = maxi(value_columns, TerminalWidth.text_columns(value))
	lines.append("情绪")
	for i in labels.size():
		var padding := (
				label_columns
				- TerminalWidth.text_columns(labels[i])
				+ 1
				+ value_columns
				- TerminalWidth.text_columns(values[i])
		)
		lines.append(labels[i] + " ".repeat(padding) + values[i])
	return lines
