class_name TerminalRowRenderer
extends RefCounted

const DIM_MIX: float = 0.42

var _canvas: Control
var _font_cache: TerminalFontCache
var _span_renderer: TerminalSpanRenderer
var _check_span: bool = false


func configure(
		canvas: Control,
		font_cache: TerminalFontCache,
		span_renderer: TerminalSpanRenderer
) -> void:
	_canvas = canvas
	_font_cache = font_cache
	_span_renderer = span_renderer


func draw_rows(buffer: TerminalBuffer, view_offset: int) -> void:
	if _canvas == null or _font_cache == null or _span_renderer == null:
		return
	var canvas_item := _canvas.get_canvas_item()
	var cols := buffer.cols
	var rows := buffer.rows
	var history := buffer.get_history()
	var start := history.count - view_offset
	var screen_chars := buffer.get_chars()
	var screen_fg := buffer.get_fg_colors()
	var screen_bg := buffer.get_bg_colors()
	var screen_attrs := buffer.get_attrs()
	_check_span = view_offset == 0 and not _span_renderer.is_empty()
	for row in rows:
		var combined := start + row
		if combined < history.count:
			var hist_chars := history.get_row_chars(combined)
			var hist_cols := mini(cols, hist_chars.size())
			if hist_cols <= 0:
				continue
			var hist_fg := history.get_row_fg(combined)
			var hist_bg := history.get_row_bg(combined)
			var hist_attrs := history.get_row_attrs(combined)
			_draw_row_background(row, hist_cols, hist_fg, hist_bg, hist_attrs, 0)
			_draw_row_glyphs(
					canvas_item, row, hist_cols, hist_chars, hist_fg, hist_bg, hist_attrs, 0
			)
		else:
			var screen_row := combined - history.count
			if screen_row < 0 or screen_row >= rows:
				continue
			var screen_base := buffer.get_row_base(screen_row)
			_draw_row_background(row, cols, screen_fg, screen_bg, screen_attrs, screen_base)
			_draw_row_glyphs(
					canvas_item,
					row,
					cols,
					screen_chars,
					screen_fg,
					screen_bg,
					screen_attrs,
					screen_base
			)


func draw_grid(
		cols: int,
		rows: int,
		view_offset: int,
		grid_color: Color
) -> void:
	var cell := _font_cache.cell_size
	var grid_width := cols * cell.x
	var grid_height := rows * cell.y
	var max_x := maxf(minf(grid_width, _canvas.size.x - 1.0), 0.5)
	var max_y := maxf(minf(grid_height, _canvas.size.y - 1.0), 0.5)
	for col in range(cols + 1):
		var x := clampf(col * cell.x, 0.5, max_x)
		for segment in _vertical_grid_segments(col, max_y, view_offset, cell):
			_canvas.draw_line(Vector2(x, segment.x), Vector2(x, segment.y), grid_color)
	for row in range(rows + 1):
		var y := clampf(row * cell.y, 0.5, max_y)
		for segment in _horizontal_grid_segments(row, max_x, view_offset, cell):
			_canvas.draw_line(Vector2(segment.x, y), Vector2(segment.y, y), grid_color)


func _draw_row_background(
		view_row: int,
		cols: int,
		fg_colors: PackedColorArray,
		bg_colors: PackedColorArray,
		attrs: PackedByteArray,
		base: int
) -> void:
	var cell := _font_cache.cell_size
	var default_bg := TerminalPalette.DEFAULT_BG_COLOR
	var col: int = 0
	while col < cols:
		var bg := bg_colors[base + col]
		if (attrs[base + col] & TerminalBuffer.ATTR_REVERSE) != 0:
			bg = fg_colors[base + col]
		var run_start := col
		col += 1
		while col < cols:
			var next_bg := bg_colors[base + col]
			if (attrs[base + col] & TerminalBuffer.ATTR_REVERSE) != 0:
				next_bg = fg_colors[base + col]
			if next_bg != bg:
				break
			col += 1
		if bg != default_bg:
			_canvas.draw_rect(
					Rect2(
							Vector2(run_start * cell.x, view_row * cell.y),
							Vector2((col - run_start) * cell.x, cell.y)
				),
					bg,
					true
			)


func _draw_row_glyphs(
		canvas_item: RID,
		view_row: int,
		cols: int,
		chars: PackedInt32Array,
		fg_colors: PackedColorArray,
		bg_colors: PackedColorArray,
		attrs: PackedByteArray,
		base: int
) -> void:
	var cell := _font_cache.cell_size
	var font_sz := _font_cache.font_size
	var row_y := view_row * cell.y
	var baseline_y := row_y + _font_cache.ascent
	var col: int = 0
	while col < cols:
		if _check_span and _span_renderer.cell_in_span(view_row, col):
			col += 1
			continue
		var index := base + col
		var code := chars[index]
		if code <= 0 or code == TerminalBuffer.SPACE:
			col += 1
			continue
		var attr := attrs[index]
		var fg := _effective_fg(fg_colors[index], bg_colors[index], attr)
		var wide := (attr & TerminalBuffer.ATTR_WIDE) != 0
		var bold := (attr & TerminalBuffer.ATTR_BOLD) != 0
		var italic := (attr & TerminalBuffer.ATTR_ITALIC) != 0
		if _draw_powerline_glyph(code, col * cell.x, row_y, cell, fg):
			col += 1
			continue
		var draw_font := _font_cache.pick_font(code, wide, bold, italic)
		var gx := col * cell.x
		if wide:
			gx += _font_cache.wide_center_offset(code, draw_font)
		draw_font.draw_char(canvas_item, Vector2(gx, baseline_y), code, font_sz, fg)
		if (attr & (TerminalBuffer.ATTR_UNDERLINE | TerminalBuffer.ATTR_STRIKETHROUGH)) != 0:
			_draw_text_decorations(col * cell.x, row_y, cell.x * (2.0 if wide else 1.0), fg, attr)
		col += 1


func _effective_fg(fg: Color, bg: Color, attr: int) -> Color:
	var out_fg := fg
	var out_bg := bg
	if (attr & TerminalBuffer.ATTR_REVERSE) != 0:
		var swap := out_fg
		out_fg = out_bg
		out_bg = swap
	if (attr & TerminalBuffer.ATTR_DIM) != 0:
		out_fg = out_fg.lerp(out_bg, DIM_MIX)
	return out_fg


func _draw_powerline_glyph(code: int, x0: float, y0: float, cell: Vector2, fg: Color) -> bool:
	if code != 0xE0B0 and code != 0xE0B2 and code != 0xE0B4 and code != 0xE0B6:
		return false
	var x1 := x0 + cell.x
	var y1 := y0 + cell.y
	var ry := cell.y * 0.5
	var cy := y0 + ry
	if code == 0xE0B0:
		_canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(x0 - 0.5, y0),
			Vector2(x1, cy),
			Vector2(x0 - 0.5, y1),
		]), fg)
		return true
	if code == 0xE0B2:
		_canvas.draw_colored_polygon(PackedVector2Array([
			Vector2(x1 + 0.5, y0),
			Vector2(x0, cy),
			Vector2(x1 + 0.5, y1),
		]), fg)
		return true
	var rx := minf(cell.x, ry)
	var pts := PackedVector2Array()
	var segs: int = 12
	if code == 0xE0B6:
		pts.append(Vector2(x1 + 0.5, y0))
		for i in range(segs + 1):
			var a := -PI * 0.5 - (PI * float(i) / float(segs))
			pts.append(Vector2(x1 + cos(a) * rx, cy + sin(a) * ry))
		pts.append(Vector2(x1 + 0.5, y1))
	else:
		pts.append(Vector2(x0 - 0.5, y0))
		for i in range(segs + 1):
			var a := -PI * 0.5 + (PI * float(i) / float(segs))
			pts.append(Vector2(x0 + cos(a) * rx, cy + sin(a) * ry))
		pts.append(Vector2(x0 - 0.5, y1))
	_canvas.draw_colored_polygon(pts, fg)
	return true


func _draw_text_decorations(x: float, y: float, span_w: float, fg: Color, attr: int) -> void:
	var cell_h := _font_cache.cell_size.y
	if (attr & TerminalBuffer.ATTR_UNDERLINE) != 0:
		_canvas.draw_rect(Rect2(Vector2(x, y + cell_h - 1.0), Vector2(span_w, 1.0)), fg, true)
	if (attr & TerminalBuffer.ATTR_STRIKETHROUGH) != 0:
		_canvas.draw_rect(Rect2(Vector2(x, y + cell_h * 0.52), Vector2(span_w, 1.0)), fg, true)


func _vertical_grid_segments(
		col: int,
		max_y: float,
		view_offset: int,
		cell: Vector2
) -> Array[Vector2]:
	var segments: Array[Vector2] = [Vector2(0.0, max_y)]
	if view_offset != 0:
		return segments
	for rect in _span_renderer.span_rects:
		if col <= rect.position.x or col >= rect.end.x:
			continue
		segments = _subtract_interval(segments, rect.position.y * cell.y, rect.end.y * cell.y)
	return segments


func _horizontal_grid_segments(
		row: int,
		max_x: float,
		view_offset: int,
		cell: Vector2
) -> Array[Vector2]:
	var segments: Array[Vector2] = [Vector2(0.0, max_x)]
	if view_offset != 0:
		return segments
	for rect in _span_renderer.span_rects:
		if row <= rect.position.y or row >= rect.end.y:
			continue
		segments = _subtract_interval(segments, rect.position.x * cell.x, rect.end.x * cell.x)
	return segments


func _subtract_interval(
		segments: Array[Vector2], cut_start: float, cut_end: float
) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for segment in segments:
		if cut_end <= segment.x or cut_start >= segment.y:
			result.append(segment)
			continue
		if cut_start > segment.x:
			result.append(Vector2(segment.x, cut_start))
		if cut_end < segment.y:
			result.append(Vector2(cut_end, segment.y))
	return result
