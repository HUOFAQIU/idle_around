class_name TerminalSpanRenderer
extends RefCounted

var spans: Array[TerminalSpan] = []
var span_rects: Array[Rect2i] = []

var _cached_layouts: Array[Dictionary] = []


func set_spans(
		new_spans: Array[TerminalSpan],
		font: Font,
		cjk_font: Font,
		font_size: int,
		cell_size: Vector2,
		pick_font: Callable
) -> void:
	spans.clear()
	for span in new_spans:
		if span != null and not span.text.is_empty():
			spans.append(span)
	rebuild_rects(font, cjk_font, font_size, cell_size, pick_font)


func clear() -> void:
	spans.clear()
	span_rects.clear()
	_cached_layouts.clear()


func get_spans() -> Array[TerminalSpan]:
	return spans.duplicate()


func get_rects() -> Array[Rect2i]:
	return span_rects.duplicate()


func is_empty() -> bool:
	return span_rects.is_empty()


func cell_in_span(row: int, col: int) -> bool:
	for rect in span_rects:
		if (
				col >= rect.position.x
				and col < rect.end.x
				and row >= rect.position.y
				and row < rect.end.y
		):
			return true
	return false


func intersects_rect(target: Rect2i) -> bool:
	for rect in span_rects:
		if rect.intersects(target):
			return true
	return false


func measure_span(
		text: String,
		rows: int,
		style: TerminalStyle,
		font: Font,
		cjk_font: Font,
		font_size: int,
		cell_size: Vector2,
		pick_font: Callable
) -> Vector2i:
	var span_rows := maxi(rows, 1)
	var scaled_size := _span_font_size(span_rows, font, cjk_font, font_size, cell_size)
	var columns := _measure_columns(
			_normalize_text(text), scaled_size, style, cell_size, pick_font
	)
	return Vector2i(maxi(columns, 1), span_rows)


func rebuild_rects(
		font: Font,
		cjk_font: Font,
		font_size: int,
		cell_size: Vector2,
		pick_font: Callable
) -> void:
	span_rects.clear()
	_cached_layouts.clear()
	if font == null or cell_size.x <= 0.0 or cell_size.y <= 0.0:
		return
	for span in spans:
		var layout := _build_span_layout(span, font, cjk_font, font_size, cell_size, pick_font)
		var cols: int = layout["cols"]
		var span_rows: int = layout["rows"]
		span_rects.append(Rect2i(span.col, span.row, maxi(cols, 1), span_rows))
		if not layout["glyphs"].is_empty() or layout["draw_bg"]:
			_cached_layouts.append(layout)


func draw_spans(canvas: Control) -> void:
	if _cached_layouts.is_empty():
		return
	var canvas_item := canvas.get_canvas_item()
	for layout in _cached_layouts:
		if layout["draw_bg"]:
			canvas.draw_rect(layout["block_rect"], layout["bg"], true)
		var color: Color = layout["fg"]
		var underline: bool = layout["underline"]
		var strikethrough: bool = layout["strikethrough"]
		var block_y: float = layout["block_y"]
		var block_height: float = layout["block_height"]
		var glyphs: Array = layout["glyphs"]
		for g in glyphs:
			var draw_font: Font = g["font"]
			draw_font.draw_char(canvas_item, g["origin"], g["code"], g["size"], color)
			if underline:
				canvas.draw_rect(
						Rect2(Vector2(g["cell_x"], block_y + block_height - 1.0), Vector2(g["width"], 1.0)),
						color,
						true
				)
			if strikethrough:
				canvas.draw_rect(
						Rect2(Vector2(g["cell_x"], block_y + block_height * 0.52), Vector2(g["width"], 1.0)),
						color,
						true
				)


func _build_span_layout(
		span: TerminalSpan,
		font: Font,
		cjk_font: Font,
		font_size: int,
		cell_size: Vector2,
		pick_font: Callable
) -> Dictionary:
	var text := _normalize_text(span.text)
	var span_rows := maxi(span.rows, 1)
	var scaled_size := _span_font_size(span_rows, font, cjk_font, font_size, cell_size)
	var block_x := span.col * cell_size.x
	var block_y := span.row * cell_size.y
	var block_height := span_rows * cell_size.y
	var color := TerminalPalette.DEFAULT_FG_COLOR
	var background := TerminalPalette.DEFAULT_BG_COLOR
	var bold := false
	var italic := false
	var underline := false
	var strikethrough := false
	if span.style != null:
		color = span.style.fg
		background = span.style.bg
		bold = span.style.bold
		italic = span.style.italic
		underline = span.style.underline
		strikethrough = span.style.strikethrough
		if span.style.reverse:
			var swap := color
			color = background
			background = swap
		if span.style.dim:
			color = color.lerp(background, 0.42)
	var glyphs: Array[Dictionary] = []
	var cursor_col: int = 0
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32:
			continue
		var wide := TerminalWidth.columns(code) == 2
		var draw_font := pick_font.call(code, wide, bold, italic) as Font
		var advance := draw_font.get_char_size(code, scaled_size).x
		if advance <= 0.0:
			advance = cell_size.x * (2.0 if wide else 1.0)
		var glyph_cols := maxi(ceili(advance / cell_size.x), 1)
		if code != TerminalBuffer.SPACE:
			var cell_x := block_x + cursor_col * cell_size.x
			var glyph_width := glyph_cols * cell_size.x
			var gx := cell_x + (glyph_width - advance) * 0.5
			var line_height := draw_font.get_height(scaled_size)
			var top := block_y + maxf((block_height - line_height) * 0.5, 0.0)
			glyphs.append({
				"font": draw_font,
				"code": code,
				"size": scaled_size,
				"origin": Vector2(gx, top + draw_font.get_ascent(scaled_size)),
				"cell_x": cell_x,
				"width": glyph_width,
			})
		cursor_col += glyph_cols
	var total_cols := maxi(cursor_col, 1)
	return {
		"cols": total_cols,
		"rows": span_rows,
		"block_rect": Rect2(Vector2(block_x, block_y), Vector2(total_cols * cell_size.x, block_height)),
		"block_y": block_y,
		"block_height": block_height,
		"bg": background,
		"draw_bg": background != TerminalPalette.DEFAULT_BG_COLOR,
		"fg": color,
		"underline": underline,
		"strikethrough": strikethrough,
		"glyphs": glyphs,
	}


func _normalize_text(text: String) -> String:
	return text.replace("\r\n", "\n").replace("\r", "").replace("\n", " ")


func _span_font_size(
		rows: int,
		font: Font,
		cjk_font: Font,
		font_size: int,
		cell_size: Vector2
) -> int:
	var span_rows := maxi(rows, 1)
	var scaled_size := font_size * span_rows
	var max_height := span_rows * cell_size.y
	while scaled_size > 1:
		var line_height := font.get_height(scaled_size) if font != null else 0.0
		if cjk_font != null:
			line_height = maxf(line_height, cjk_font.get_height(scaled_size))
		if line_height <= max_height:
			break
		scaled_size -= 1
	return maxi(scaled_size, 1)


func _measure_columns(
		text: String,
		scaled_size: int,
		style: TerminalStyle,
		cell_size: Vector2,
		pick_font: Callable
) -> int:
	var columns: int = 0
	var bold := style != null and style.bold
	var italic := style != null and style.italic
	for i in text.length():
		var code := text.unicode_at(i)
		if code < 32:
			continue
		var wide := TerminalWidth.columns(code) == 2
		var draw_font := pick_font.call(code, wide, bold, italic) as Font
		var advance := draw_font.get_char_size(code, scaled_size).x
		if advance <= 0.0:
			advance = cell_size.x * (2.0 if wide else 1.0)
		columns += maxi(ceili(advance / cell_size.x), 1)
	return columns
