class_name TerminalTui
extends RefCounted

const TerminalIconsScript = preload("res://scripts/terminal/terminal_icons.gd")
const ESC: String = "\u001B"
const RESET: String = "\u001B[0m"
const MAX_COLUMN_WIDTH: int = 36


static func sgr(codes: String, text: String) -> String:
	return "%s[%sm%s%s" % [ESC, codes, text, RESET]


static func fg(color_index: int, text: String, bold_on: bool = false) -> String:
	var code := _fg_code(color_index)
	var spec := "1;%d" % code if bold_on else str(code)
	return sgr(spec, text)


static func dim(text: String, italic_on: bool = false) -> String:
	return sgr("2;3" if italic_on else "2", text)


static func _pill_text(seg: Dictionary, bg_idx: int) -> String:
	var fg_idx := int(seg.get("fg", 0))
	var bold_on := bool(seg.get("bold", true))
	var spec := "%s%d;%d" % ["1;" if bold_on else "", _fg_code(fg_idx), _bg_code(bg_idx)]
	return sgr(spec, String(seg.get("text", "")))


static func pills(
		segments: Array[Dictionary],
		use_nerd: bool = false,
		rounded: bool = false
) -> String:
	var arrow := TerminalIconsScript.get_icon("powerline", use_nerd)
	var left_cap := TerminalIconsScript.get_icon("pill_left", use_nerd) if rounded else ""
	var right_cap := TerminalIconsScript.get_icon("pill_right", use_nerd) if rounded else arrow
	var out := ""
	for index in segments.size():
		var seg := segments[index]
		var bg_idx := int(seg.get("bg", 4))
		if index == 0 and not left_cap.is_empty():
			out += sgr(str(_fg_code(bg_idx)), left_cap)
		out += _pill_text(seg, bg_idx)
		if index + 1 < segments.size():
			if rounded or not arrow.is_empty():
				var next_bg := int(segments[index + 1].get("bg", 0))
				out += sgr("%d;%d" % [_fg_code(bg_idx), _bg_code(next_bg)], arrow)
		elif not right_cap.is_empty():
			out += sgr(str(_fg_code(bg_idx)), right_cap)
	return out


static func progress_bar(ratio: float, width: int = 16, fill_color: int = 2) -> String:
	var clamped := clampf(ratio, 0.0, 1.0)
	var filled := clampi(roundi(clamped * float(width)), 0, width)
	var empty := width - filled
	var full_part := fg(fill_color, TerminalIconsScript.BAR_FULL.repeat(filled))
	var empty_part := dim(TerminalIconsScript.BAR_EMPTY.repeat(empty))
	return "%s%s%s %s" % [
		dim("["),
		full_part + empty_part,
		dim("]"),
		fg(3, "%3d%%" % roundi(clamped * 100.0)),
	]


static func sparkline(values: Array, color_index: int = 6) -> String:
	if values.is_empty():
		return ""
	var lo := float(values[0])
	var hi := lo
	for v in values:
		var fv := float(v)
		lo = minf(lo, fv)
		hi = maxf(hi, fv)
	var span := maxf(hi - lo, 0.0001)
	var levels := TerminalIconsScript.SPARK_BLOCKS.length() - 1
	var bars := ""
	for v in values:
		var idx := clampi(roundi((float(v) - lo) / span * float(levels)), 0, levels)
		bars += TerminalIconsScript.SPARK_BLOCKS[idx]
	return fg(color_index, bars)


static func box(
		title: String,
		body_lines: PackedStringArray,
		border_color: int = 8
) -> PackedStringArray:
	var inner_w := _visible_columns(title) + (2 if not title.is_empty() else 0)
	for line in body_lines:
		inner_w = maxi(inner_w, _visible_columns(line))
	inner_w = maxi(inner_w, 8)
	var out := PackedStringArray()
	if title.is_empty():
		out.append(fg(
				border_color,
				TerminalIconsScript.BOX_TL
				+ TerminalIconsScript.BOX_H.repeat(inner_w
						+ 2)
				+ TerminalIconsScript.BOX_TR
		))
	else:
		var title_w := _visible_columns(title)
		var fill_w := maxi(inner_w - title_w, 0)
		out.append(
				fg(border_color, TerminalIconsScript.BOX_TL + TerminalIconsScript.BOX_H + " ")
				+ fg(4, title, true)
				+ fg(border_color, " " + TerminalIconsScript.BOX_H.repeat(fill_w) + TerminalIconsScript.BOX_TR)
		)
	var vbar := fg(border_color, TerminalIconsScript.BOX_V)
	for line in body_lines:
		out.append("%s %s %s" % [vbar, _pad_ansi(line, inner_w), vbar])
	out.append(fg(
			border_color,
			TerminalIconsScript.BOX_BL
			+ TerminalIconsScript.BOX_H.repeat(inner_w
					+ 2)
			+ TerminalIconsScript.BOX_BR
	))
	return out


static func table(
		rows: Array,
		columns: Array[String] = [],
		max_col_width: int = MAX_COLUMN_WIDTH
) -> PackedStringArray:
	var out := PackedStringArray()
	if rows.is_empty():
		return out
	var cols := _resolve_columns(rows, columns)
	if cols.is_empty():
		return out
	var cap := maxi(max_col_width, 4)
	var widths: Array[int] = []
	for col in cols:
		widths.append(mini(TerminalWidth.text_columns(col), cap))
	var formatted_rows: Array[Array] = []
	for row in rows:
		if not row is Dictionary:
			continue
		var dict := row as Dictionary
		var cells: Array[String] = []
		for idx in cols.size():
			var cell_text := _truncate_ansi(_format_cell(dict.get(cols[idx], null)), cap)
			var vis_w := _visible_columns(cell_text)
			if vis_w > widths[idx]:
				widths[idx] = vis_w
			cells.append(cell_text)
		formatted_rows.append(cells)

	_append_table_header(out, cols, widths, cap)
	for cells_var in formatted_rows:
		var cells := cells_var as Array[String]
		var parts: PackedStringArray = PackedStringArray()
		for idx in cols.size():
			parts.append(_pad_ansi(cells[idx], widths[idx]))
		out.append("  ".join(parts))
	return out


static func _append_table_header(
		out: PackedStringArray,
		cols: Array[String],
		widths: Array[int],
		cap: int
) -> void:
	var header_parts: PackedStringArray = PackedStringArray()
	var divider_parts: PackedStringArray = PackedStringArray()
	for idx in cols.size():
		var header_label := _truncate_ansi(fg(4, cols[idx], true), cap)
		header_parts.append(_pad_ansi(header_label, widths[idx]))
		divider_parts.append("─".repeat(widths[idx]))
	out.append("  ".join(header_parts))
	out.append(dim("──".join(divider_parts)))


static func tree(
		value: Variant,
		root_label: String = "",
		use_nerd: bool = false
) -> PackedStringArray:
	var out := PackedStringArray()
	if not root_label.is_empty():
		out.append(fg(4, root_label, true))
	_append_tree_children(out, value, "", use_nerd)
	return out


static func _append_tree_children(
		out: PackedStringArray,
		value: Variant,
		prefix: String,
		use_nerd: bool
) -> void:
	if value is Dictionary:
		_append_tree_dictionary(out, value, prefix, use_nerd)
	elif value is Array:
		var arr := value as Array
		for index in arr.size():
			var child: Variant = arr[index]
			var is_last := index == arr.size() - 1
			var branch := dim(TerminalIconsScript.TREE_LAST if is_last else TerminalIconsScript.TREE_BRANCH)
			var next_prefix := prefix + (
					TerminalIconsScript.TREE_SPACE
					if is_last
					else dim(TerminalIconsScript.TREE_PIPE)
			)
			if _is_container(child) and not _is_empty_container(child):
				out.append("%s%s%s" % [prefix, branch, fg(5, "[%d]" % index, true)])
				_append_tree_children(out, child, next_prefix, use_nerd)
			else:
				out.append("%s%s%s" % [prefix, branch, _format_cell(child)])
	else:
		out.append(prefix + _format_cell(value))


static func _append_tree_dictionary(
		out: PackedStringArray,
		value: Dictionary,
		prefix: String,
		use_nerd: bool
) -> void:
	var dict := value as Dictionary
	var keys := dict.keys()
	for index in keys.size():
		var key := String(keys[index])
		var child: Variant = dict[keys[index]]
		var is_last := index == keys.size() - 1
		var branch := dim(TerminalIconsScript.TREE_LAST if is_last else TerminalIconsScript.TREE_BRANCH)
		var next_prefix := prefix + (
				TerminalIconsScript.TREE_SPACE
				if is_last
				else dim(TerminalIconsScript.TREE_PIPE)
		)
		if _is_container(child) and not _is_empty_container(child):
			var folder := fg(4, TerminalIconsScript.get_icon("folder", use_nerd))
			out.append("%s%s%s %s" % [prefix, branch, folder, fg(6, key, true)])
			_append_tree_children(out, child, next_prefix, use_nerd)
		else:
			out.append("%s%s%s %s" % [prefix, branch, fg(6, key + ":"), _format_cell(child)])


static func _format_cell(value: Variant) -> String:
	if value == null:
		return dim("null", true)
	if value is bool:
		return fg(2, "true") if bool(value) else fg(1, "false")
	if value is int or value is float:
		return fg(3, str(value))
	if value is Color:
		return fg(5, (value as Color).to_html())
	if value is Vector2 or value is Vector2i:
		return fg(3, "(%s, %s)" % [value.x, value.y])
	return _format_text_cell(value)


static func _format_text_cell(value: Variant) -> String:
	if value is Array:
		var arr := value as Array
		if arr.is_empty():
			return dim("[]", true)
		var parts: PackedStringArray = PackedStringArray()
		for item in arr:
			parts.append(String(item))
		return ", ".join(parts).replace("\r\n", " ").replace("\n", " ").replace("\r", "")
	if value is Dictionary:
		var dict := value as Dictionary
		return dim("{}", true) if dict.is_empty() else dim("{%d}" % dict.size(), true)
	var text := String(value).replace("\r\n", " ").replace("\n", " ").replace("\r", "")
	if text.is_empty():
		return dim("-", true)
	return text


static func _resolve_columns(rows: Array, explicit: Array[String]) -> Array[String]:
	if not explicit.is_empty():
		return explicit
	var cols: Array[String] = []
	for row in rows:
		if not row is Dictionary:
			continue
		for key in (row as Dictionary).keys():
			var k := String(key)
			if not cols.has(k):
				cols.append(k)
	return cols


static func _is_container(value: Variant) -> bool:
	return value is Dictionary or value is Array


static func _is_empty_container(value: Variant) -> bool:
	if value is Dictionary:
		return (value as Dictionary).is_empty()
	if value is Array:
		return (value as Array).is_empty()
	return false


static func _pad_ansi(text: String, target_width: int) -> String:
	var pad := target_width - _visible_columns(text)
	if pad <= 0:
		return text
	return text + " ".repeat(pad)


static func _truncate_ansi(text: String, max_width: int) -> String:
	if _visible_columns(text) <= max_width:
		return text
	var limit := maxi(max_width - 1, 1)
	var out := ""
	var cols: int = 0
	var has_esc := false
	var index: int = 0
	var length := text.length()
	while index < length:
		var code := text.unicode_at(index)
		if code == 27 and index + 1 < length and text.unicode_at(index + 1) == 0x5B:
			has_esc = true
			var seq_start := index
			index = _escape_end(index, length, text)
			out += text.substr(seq_start, index - seq_start)
			continue
		var w := TerminalWidth.columns(code)
		if cols + w > limit:
			break
		out += text[index]
		cols += w
		index += 1
	out += "…"
	if has_esc:
		out += RESET
	return out


static func _escape_end(index: int, length: int, text: String) -> int:
	index += 2
	while index < length:
		var c := text.unicode_at(index)
		index += 1
		if c >= 0x40 and c <= 0x7E:
			break
	return index


static func _visible_columns(text: String) -> int:
	var total: int = 0
	var index: int = 0
	var length := text.length()
	while index < length:
		var code := text.unicode_at(index)
		if code == 27 and index + 1 < length and text.unicode_at(index + 1) == 0x5B:
			index += 2
			while index < length:
				var c := text.unicode_at(index)
				index += 1
				if c >= 0x40 and c <= 0x7E:
					break
			continue
		total += TerminalWidth.columns(code)
		index += 1
	return total


static func _fg_code(index: int) -> int:
	var clamped := clampi(index, 0, 15)
	return (30 + clamped) if clamped < 8 else (90 + clamped - 8)


static func _bg_code(index: int) -> int:
	var clamped := clampi(index, 0, 15)
	return (40 + clamped) if clamped < 8 else (100 + clamped - 8)
