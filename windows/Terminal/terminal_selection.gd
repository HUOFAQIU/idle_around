class_name TerminalSelection
extends RefCounted

const SELECTION_COLOR: Color = Color(0.48, 0.64, 0.97, 0.32)

var selecting: bool = false
var anchor: Vector2i = Vector2i(-1, -1)
var focus: Vector2i = Vector2i(-1, -1)


func has_selection() -> bool:
	return anchor.x >= 0 and focus.x >= 0 and anchor != focus


func clear() -> bool:
	if anchor.x < 0 and focus.x < 0:
		return false
	selecting = false
	anchor = Vector2i(-1, -1)
	focus = Vector2i(-1, -1)
	return true


func begin_at(cell: Vector2i) -> bool:
	if cell.x < 0:
		return false
	selecting = true
	anchor = cell
	focus = cell
	return true


func update_focus(cell: Vector2i) -> bool:
	if cell.x >= 0 and cell != focus:
		focus = cell
		return true
	return false


func end_drag() -> bool:
	selecting = false
	if anchor == focus:
		return clear()
	return false


func on_history_evicted(evicted: int) -> bool:
	if evicted <= 0 or not has_selection():
		return false
	anchor.y -= evicted
	focus.y -= evicted
	if anchor.y < 0 or focus.y < 0:
		return clear()
	return false


func bounds() -> Array[Vector2i]:
	if anchor.y < focus.y or (anchor.y == focus.y and anchor.x <= focus.x):
		return [anchor, focus]
	return [focus, anchor]


func get_selected_text(buffer: TerminalBuffer) -> String:
	if buffer == null or not has_selection():
		return ""
	var sel_bounds := bounds()
	var start_cell := sel_bounds[0]
	var end_cell := sel_bounds[1]
	var history := buffer.get_history()
	var cols := buffer.cols
	var rows := buffer.rows
	var screen_chars := buffer.get_chars()
	var lines: PackedStringArray = PackedStringArray()
	for combined in range(start_cell.y, end_cell.y + 1):
		var c_from := clampi(start_cell.x if combined == start_cell.y else 0, 0, cols - 1)
		var c_to := clampi(end_cell.x if combined == end_cell.y else cols - 1, 0, cols - 1)
		if combined >= 0 and combined < history.count:
			var h_chars := history.get_row_chars(combined)
			lines.append(_selected_line(h_chars, 0, c_from, c_to, mini(cols, h_chars.size())))
		else:
			var screen_row := combined - history.count
			if screen_row < 0 or screen_row >= rows:
				continue
			lines.append(
					_selected_line(screen_chars, buffer.get_row_base(screen_row), c_from, c_to, cols)
			)
	return "\n".join(lines)


func draw_selection(
		overlay: Control,
		buffer: TerminalBuffer,
		view_offset: int,
		cell_size: Vector2
) -> void:
	if not has_selection():
		return
	var cols := buffer.cols
	var rows := buffer.rows
	var start := buffer.get_history().count - view_offset
	var sel_bounds := bounds()
	var start_cell := sel_bounds[0]
	var end_cell := sel_bounds[1]
	var row_from := maxi(start_cell.y - start, 0)
	var row_to := mini(end_cell.y - start, rows - 1)
	for view_row in range(row_from, row_to + 1):
		var combined_row := start + view_row
		var c_from := clampi(start_cell.x if combined_row == start_cell.y else 0, 0, cols - 1)
		var c_to := clampi(end_cell.x if combined_row == end_cell.y else cols - 1, 0, cols - 1)
		if c_to >= c_from:
			overlay.draw_rect(
					Rect2(
							Vector2(c_from * cell_size.x, view_row * cell_size.y),
							Vector2((c_to - c_from + 1) * cell_size.x, cell_size.y)
				),
					SELECTION_COLOR,
					true
			)


func draw_cursor(
		overlay: Control,
		buffer: TerminalBuffer,
		font_cache: TerminalFontCache,
		span_renderer: TerminalSpanRenderer
) -> void:
	var cols := buffer.cols
	var rows := buffer.rows
	var chars := buffer.get_chars()
	var fg_colors := buffer.get_fg_colors()
	var bg_colors := buffer.get_bg_colors()
	var attrs := buffer.get_attrs()
	var col := mini(buffer.cursor_col, cols - 1)
	var row := mini(buffer.cursor_row, rows - 1)
	var cell := font_cache.cell_size
	var index := buffer.get_row_base(row) + col
	var attr := attrs[index]
	var code := chars[index]
	var wide := (attr & TerminalBuffer.ATTR_WIDE) != 0 and code > 0
	var cursor_rect := Rect2i(col, row, 2 if wide else 1, 1)
	if span_renderer.intersects_rect(cursor_rect):
		return
	var cursor_color := fg_colors[index]
	var text_color := bg_colors[index]
	if (attr & TerminalBuffer.ATTR_REVERSE) != 0:
		cursor_color = bg_colors[index]
		text_color = fg_colors[index]
	var rect := Rect2(
			Vector2(col * cell.x, row * cell.y),
			Vector2(cell.x * cursor_rect.size.x, cell.y)
	)
	overlay.draw_rect(rect, cursor_color, true)
	if code <= 0 or code == TerminalBuffer.SPACE:
		return
	var draw_font := font_cache.pick_font(
			code,
			wide,
			(attr & TerminalBuffer.ATTR_BOLD) != 0,
			(attr & TerminalBuffer.ATTR_ITALIC) != 0
	)
	var gx := col * cell.x
	if wide:
		gx += font_cache.wide_center_offset(code, draw_font)
	draw_font.draw_char(
			overlay.get_canvas_item(),
			Vector2(gx, row * cell.y + font_cache.ascent),
			code,
			font_cache.font_size,
			text_color
	)


func _selected_line(
		chars: PackedInt32Array,
		base: int,
		c_from: int,
		c_to: int,
		row_limit: int
) -> String:
	var line := ""
	var col_end := mini(c_to + 1, row_limit)
	for col in range(c_from, col_end):
		var code := chars[base + col]
		if code == TerminalBuffer.WIDE_CONTINUATION:
			continue
		line += String.chr(code if code > 0 else TerminalBuffer.SPACE)
	return line.strip_edges(false, true)
