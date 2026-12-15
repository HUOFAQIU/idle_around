class_name TerminalView
extends Control

signal selection_copied(text: String)
signal scroll_changed(offset: int)

const FALLBACK_FONTS: Array[String] = [
	"OpenMono Nerd", "OpenMono Nerd Font Mono", "JetBrainsMono Nerd Font Mono",
	"CaskaydiaMono Nerd Font Mono", "Maple Mono NF", "MesloLGS NF",
	"Cascadia Mono", "Consolas", "JetBrains Mono", "DejaVu Sans Mono",
	"Liberation Mono", "Courier New", "monospace",
]
const CJK_FALLBACK_FONTS: Array[String] = [
	"Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC",
	"Source Han Sans SC", "Sarasa Mono SC", "PingFang SC", "SimHei",
]
const CURSOR_BLINK_INTERVAL: float = 0.5
const BUNDLED_NERD_FONTS: Array[String] = [
	"res://assets/fonts/OpenMonoNerd-Regular.ttf",
	"res://assets/fonts/JetBrainsMonoNerdFontMono-Regular.ttf",
	"res://assets/fonts/MapleMono-NF-Regular.ttf",
]
const BUNDLED_OPENMONO_REGULAR: String = "res://assets/fonts/OpenMonoNerd-Regular.ttf"
const BUNDLED_OPENMONO_BOLD: String = "res://assets/fonts/OpenMonoNerd-Bold.ttf"
const BUNDLED_OPENMONO_ITALIC: String = "res://assets/fonts/OpenMonoNerd-Italic.ttf"
const BUNDLED_OPENMONO_BOLD_ITALIC: String = "res://assets/fonts/OpenMonoNerd-BoldItalic.ttf"
const BOLD_EMBOLDEN: float = 0.6
const ITALIC_SKEW: float = -0.22
const DIM_MIX: float = 0.42
const GLYPH_CACHE_LIMIT: int = 2048
const DEBUG_GRID_COLOR: Color = Color(1.0, 1.0, 1.0, 0.05)
const SELECTION_COLOR: Color = Color(0.48, 0.64, 0.97, 0.32)

static var _shared_font: Font
static var _shared_cjk_font: Font
static var _shared_variations: Dictionary = {}
static var _active_instances: int = 0

@export var font_size: int = 16
@export var font: Font
## 双宽字符字体；留空时自动按 CJK_FALLBACK_FONTS 找系统字体
@export var cjk_font: Font
@export var cursor_visible: bool = true
## 调试用：在字符格边界画网格线；正式显示保持关闭
@export var debug_grid: bool = false
## 不画终端自己的背景，露出父级面板底色；嵌在 Tooltip 等面板里时使用
@export var transparent_background: bool = false
## 回看历史上限（行）；0 表示不保留历史
@export var scrollback_lines: int = 1000
## 允许鼠标拖选并复制文本
@export var selection_enabled: bool = true

var buffer: TerminalBuffer
var view_offset: int = 0
var auto_scroll: bool = true

var _cell_size: Vector2 = Vector2(8.0, 16.0)
var _ascent: float = 0.0
var _metrics_font: Font
var _metrics_cjk_font: Font
var _metrics_font_size: int = -1
var _has_nerd_font_cached: int = -1
var _cjk_hit_cache: Dictionary = {}
var _wide_offset_cache: Dictionary = {}
var _bold_font: Font
var _italic_font: Font
var _bold_italic_font: Font
var _ui_font: FontVariation
var _bold_cjk_font: FontVariation
var _italic_cjk_font: FontVariation
var _bold_italic_cjk_font: FontVariation
var _ansi_parser: TerminalAnsiParser
var _cursor_on: bool = true
var _blink_timer: Timer
var _overlay: Overlay
var _span_renderer := TerminalSpanRenderer.new()
var _selecting: bool = false
var _sel_anchor: Vector2i = Vector2i(-1, -1)
var _sel_focus: Vector2i = Vector2i(-1, -1)
var _counted_instance: bool = false


static func _get_shared_style_fonts(base: Font) -> Array[Font]:
	var key := base.get_instance_id()
	var existing: Variant = _shared_variations.get(key)
	if existing != null:
		return existing
	if base.resource_path == BUNDLED_OPENMONO_REGULAR:
		var b_font := _try_load_font(BUNDLED_OPENMONO_BOLD)
		var i_font := _try_load_font(BUNDLED_OPENMONO_ITALIC)
		var bi_font := _try_load_font(BUNDLED_OPENMONO_BOLD_ITALIC)
		if b_font != null and i_font != null and bi_font != null:
			var native_tuple: Array[Font] = [b_font, i_font, bi_font]
			_shared_variations[key] = native_tuple
			return native_tuple
	var synth := _get_shared_variations(base)
	var synth_tuple: Array[Font] = [synth[0], synth[1], synth[2]]
	_shared_variations[key] = synth_tuple
	return synth_tuple


static func _try_load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Font
	return null


static func _get_shared_variations(base: Font) -> Array[FontVariation]:
	var key := base.get_instance_id() + 1
	var existing: Variant = _shared_variations.get(key)
	if existing != null:
		return existing
	var bold_v := FontVariation.new()
	bold_v.base_font = base
	bold_v.variation_embolden = BOLD_EMBOLDEN
	var italic_v := FontVariation.new()
	italic_v.base_font = base
	italic_v.variation_transform = Transform2D(
			Vector2(1.0, 0.0),
			Vector2(ITALIC_SKEW, 1.0),
			Vector2.ZERO
	)
	var bold_italic_v := FontVariation.new()
	bold_italic_v.base_font = base
	bold_italic_v.variation_embolden = BOLD_EMBOLDEN
	bold_italic_v.variation_transform = Transform2D(
			Vector2(1.0, 0.0),
			Vector2(ITALIC_SKEW, 1.0),
			Vector2.ZERO
	)
	var tuple: Array[FontVariation] = [bold_v, italic_v, bold_italic_v]
	_shared_variations[key] = tuple
	return tuple


func _enter_tree() -> void:
	if not _counted_instance:
		_counted_instance = true
		_active_instances += 1


func _ready() -> void:
	clip_contents = true
	_ensure_font()
	_refresh_metrics()
	_overlay = Overlay.new()
	_overlay.owner_view = self
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	if cursor_visible:
		_blink_timer = Timer.new()
		_blink_timer.wait_time = CURSOR_BLINK_INTERVAL
		_blink_timer.autostart = is_visible_in_tree()
		_blink_timer.timeout.connect(_on_blink_timeout)
		add_child(_blink_timer)
	resized.connect(_sync_grid_to_size)
	_sync_grid_to_size()


func _exit_tree() -> void:
	if _counted_instance:
		_counted_instance = false
		_active_instances = maxi(_active_instances - 1, 0)
		if _active_instances == 0:
			_shared_font = null
			_shared_cjk_font = null
			_shared_variations.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _blink_timer != null:
		if is_visible_in_tree() and cursor_visible:
			_cursor_on = true
			_blink_timer.start()
			_queue_overlay_redraw()
		else:
			_blink_timer.stop()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
		return
	if not selection_enabled:
		return
	if _selecting and event is InputEventMouseMotion:
		_handle_selection_motion(event)
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and key.ctrl_pressed and key.keycode == KEY_C and has_selection():
			copy_selection()
			accept_event()


func _handle_selection_motion(event: InputEventMouseMotion) -> void:
	var cell := _combined_cell_at(event.position)
	if cell.x >= 0 and cell != _sel_focus:
		_sel_focus = cell
		_queue_overlay_redraw()


func _handle_mouse_button(button: InputEventMouseButton) -> void:
	if button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		scroll_by(3 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -3)
		accept_event()
		return
	if not selection_enabled:
		return
	if button.button_index == MOUSE_BUTTON_LEFT:
		_handle_selection_button(button)
	elif button.pressed and button.button_index == MOUSE_BUTTON_RIGHT and has_selection():
		copy_selection()
		clear_selection()
		accept_event()


func _handle_selection_button(button: InputEventMouseButton) -> void:
	if button.pressed:
		var cell := _combined_cell_at(button.position)
		if cell.x >= 0:
			_selecting = true
			_sel_anchor = cell
			_sel_focus = cell
			_queue_overlay_redraw()
	else:
		_selecting = false
		if _sel_anchor == _sel_focus:
			clear_selection()


func has_selection() -> bool:
	return _sel_anchor.x >= 0 and _sel_focus.x >= 0 and _sel_anchor != _sel_focus


func clear_selection() -> void:
	if _sel_anchor.x < 0 and _sel_focus.x < 0:
		return
	_selecting = false
	_sel_anchor = Vector2i(-1, -1)
	_sel_focus = Vector2i(-1, -1)
	_queue_overlay_redraw()


func copy_selection() -> bool:
	var selected := get_selected_text()
	if selected.is_empty():
		return false
	DisplayServer.clipboard_set(selected)
	selection_copied.emit(selected)
	return true


func get_selected_text() -> String:
	if buffer == null or not has_selection():
		return ""
	var bounds := _selection_bounds()
	var start_cell: Vector2i = bounds[0]
	var end_cell: Vector2i = bounds[1]
	var history := buffer.get_history()
	var cols := buffer.cols
	var rows := buffer.rows
	var screen_chars := buffer.get_chars()
	var lines: PackedStringArray = PackedStringArray()
	for combined in range(start_cell.y, end_cell.y + 1):
		var c_from := start_cell.x if combined == start_cell.y else 0
		var c_to := end_cell.x if combined == end_cell.y else cols - 1
		c_from = clampi(c_from, 0, cols - 1)
		c_to = clampi(c_to, 0, cols - 1)
		var chars: PackedInt32Array
		var base: int
		var row_limit := cols
		if combined >= 0 and combined < history.count:
			chars = history.get_row_chars(combined)
			base = 0
			row_limit = mini(cols, chars.size())
		else:
			var screen_row := combined - history.count
			if screen_row < 0 or screen_row >= rows:
				continue
			chars = screen_chars
			base = buffer.get_row_base(screen_row)
		lines.append(_selected_line(chars, base, c_from, c_to, row_limit))
	return "\n".join(lines)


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


func write_text(text: String, style: TerminalStyle = null) -> void:
	if buffer == null:
		return
	var history_before := _history_pushed()
	var count_before := _history_count()
	buffer.write_text(text, style)
	_after_write(history_before, count_before)


func write_line(text: String, style: TerminalStyle = null) -> void:
	if buffer == null:
		return
	var history_before := _history_pushed()
	var count_before := _history_count()
	buffer.write_line(text, style)
	_after_write(history_before, count_before)


func write_ansi(text: String) -> void:
	if buffer == null:
		return
	if _ansi_parser == null:
		_ansi_parser = TerminalAnsiParser.new()
	var history_before := _history_pushed()
	var count_before := _history_count()
	_ansi_parser.write(buffer, text)
	_after_write(history_before, count_before)


func write_ansi_line(text: String) -> void:
	write_ansi(text + "\n")


func write_ansi_lines(lines: PackedStringArray) -> void:
	if buffer == null or lines.is_empty():
		return
	if _ansi_parser == null:
		_ansi_parser = TerminalAnsiParser.new()
	var history_before := _history_pushed()
	var count_before := _history_count()
	for line in lines:
		_ansi_parser.write(buffer, line + "\n")
	_after_write(history_before, count_before)


func has_nerd_font() -> bool:
	_ensure_font()
	if _has_nerd_font_cached < 0:
		_has_nerd_font_cached = 1 if (font != null and font.has_char(0xE0B0)) else 0
	return _has_nerd_font_cached == 1


func set_content(
		lines: PackedStringArray, style: TerminalStyle = null, start_row: int = 0
) -> void:
	if buffer == null:
		return
	buffer.clear()
	reset_ansi()
	clear_spans()
	clear_selection()
	var text := "\n".join(lines)
	if not text.is_empty():
		buffer.cursor_row = clampi(start_row, 0, buffer.rows - 1)
		buffer.cursor_col = 0
		buffer.write_text(text, style)
	_set_view_offset(0)
	auto_scroll = true
	_restart_cursor_blink()
	_queue_full_redraw()


func set_ansi_content(lines: PackedStringArray, start_row: int = 0) -> void:
	if buffer == null:
		return
	buffer.clear()
	reset_ansi()
	clear_spans()
	clear_selection()
	var text := "\n".join(lines)
	if not text.is_empty():
		buffer.cursor_row = clampi(start_row, 0, buffer.rows - 1)
		buffer.cursor_col = 0
		if _ansi_parser == null:
			_ansi_parser = TerminalAnsiParser.new()
		_ansi_parser.write(buffer, text)
	_set_view_offset(0)
	auto_scroll = true
	_restart_cursor_blink()
	_queue_full_redraw()


func append_line(text: String, style: TerminalStyle = null) -> void:
	write_line(text, style)


func append_ansi_line(text: String) -> void:
	write_ansi_line(text)


func scroll_to_bottom() -> void:
	_set_view_offset(0)
	auto_scroll = true
	_queue_full_redraw()


func scroll_by(lines: int) -> void:
	if buffer == null:
		return
	var history := buffer.get_history()
	var target := clampi(view_offset + lines, 0, history.count)
	if target == view_offset:
		return
	_set_view_offset(target)
	auto_scroll = target == 0
	_queue_full_redraw()


func set_auto_scroll(enabled: bool) -> void:
	if enabled:
		scroll_to_bottom()
	else:
		auto_scroll = false


func is_at_bottom() -> bool:
	return view_offset == 0


func get_scrollback_count() -> int:
	if buffer == null:
		return 0
	return buffer.get_history().count


func reset_ansi() -> void:
	if _ansi_parser != null:
		_ansi_parser.reset()


func clear() -> void:
	if buffer == null:
		return
	buffer.clear()
	reset_ansi()
	clear_spans()
	clear_selection()
	_set_view_offset(0)
	auto_scroll = true
	_restart_cursor_blink()
	_queue_full_redraw()


func set_debug_grid(enabled: bool) -> void:
	if debug_grid == enabled:
		return
	debug_grid = enabled
	queue_redraw()


func set_spans(spans: Array[TerminalSpan]) -> void:
	_ensure_font()
	_refresh_metrics()
	_span_renderer.set_spans(spans)
	_queue_full_redraw()


func clear_spans() -> void:
	if _span_renderer.is_empty():
		return
	_span_renderer.clear()
	_queue_full_redraw()


func get_spans() -> Array[TerminalSpan]:
	return _span_renderer.get_spans()


func get_span_rects() -> Array[Rect2i]:
	return _span_renderer.get_rects()


func measure_span(text: String, rows: int = 2, style: TerminalStyle = null) -> Vector2i:
	_ensure_font()
	_refresh_metrics()
	return _span_renderer.measure_span(text, rows, style)


func fit_text(text: String, reserved_rows: int = 0, min_cols: int = 1) -> Vector2i:
	_ensure_font()
	_refresh_metrics()
	var normalized := text.replace("\r\n", "\n").replace("\r", "")
	var cols := maxi(min_cols, 1)
	var body_rows: int = 0
	if not normalized.is_empty():
		var lines := normalized.split("\n")
		body_rows = maxi(lines.size(), 1)
		for line in lines:
			var width: int = 0
			for i in line.length():
				width += TerminalWidth.columns(line.unicode_at(i))
			cols = maxi(cols, width)
	var rows := maxi(reserved_rows + body_rows, 1)
	if buffer == null:
		buffer = TerminalBuffer.new(cols, rows, scrollback_lines)
	else:
		buffer.resize(cols, rows)
		buffer.clear()
	clear_spans()
	clear_selection()
	_set_view_offset(0)
	auto_scroll = true
	custom_minimum_size = Vector2(cols * _cell_size.x, rows * _cell_size.y)
	_queue_full_redraw()
	return Vector2i(cols, rows)


func get_cell_size() -> Vector2:
	return _cell_size


func get_grid_size() -> Vector2i:
	if buffer == null:
		return Vector2i.ZERO
	return Vector2i(buffer.cols, buffer.rows)


func cell_at_local_position(local_position: Vector2) -> Vector2i:
	if buffer == null or _cell_size.x <= 0.0 or _cell_size.y <= 0.0:
		return Vector2i(-1, -1)
	var col := int(floor(local_position.x / _cell_size.x))
	var row := int(floor(local_position.y / _cell_size.y))
	if col < 0 or row < 0 or col >= buffer.cols or row >= buffer.rows:
		return Vector2i(-1, -1)
	return Vector2i(col, row)


func _draw() -> void:
	if buffer == null:
		return
	if not transparent_background:
		draw_rect(Rect2(Vector2.ZERO, size), TerminalPalette.DEFAULT_BG_COLOR, true)
	var canvas_item := get_canvas_item()
	var cols := buffer.cols
	var rows := buffer.rows
	var history := buffer.get_history()
	_clamp_view_offset()
	var start := history.count - view_offset
	var screen_chars := buffer.get_chars()
	var screen_fg := buffer.get_fg_colors()
	var screen_bg := buffer.get_bg_colors()
	var screen_attrs := buffer.get_attrs()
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
			_draw_row_glyphs(canvas_item, row, hist_cols, hist_chars, hist_fg, hist_bg, hist_attrs, 0)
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
	if view_offset == 0:
		_span_renderer.draw_spans(self)
	if debug_grid:
		_draw_grid(cols, rows)


func _draw_overlay(overlay: Control) -> void:
	if buffer == null:
		return
	var cols := buffer.cols
	var rows := buffer.rows
	var history := buffer.get_history()
	_clamp_view_offset()
	if has_selection():
		var start := history.count - view_offset
		var bounds := _selection_bounds()
		var start_cell: Vector2i = bounds[0]
		var end_cell: Vector2i = bounds[1]
		var row_from := maxi(start_cell.y - start, 0)
		var row_to := mini(end_cell.y - start, rows - 1)
		for view_row in range(row_from, row_to + 1):
			var combined_row := start + view_row
			var c_from := start_cell.x if combined_row == start_cell.y else 0
			var c_to := end_cell.x if combined_row == end_cell.y else cols - 1
			c_from = clampi(c_from, 0, cols - 1)
			c_to = clampi(c_to, 0, cols - 1)
			if c_to >= c_from:
				overlay.draw_rect(
						Rect2(
								Vector2(c_from * _cell_size.x, view_row * _cell_size.y),
								Vector2((c_to - c_from + 1) * _cell_size.x, _cell_size.y)
					),
						SELECTION_COLOR,
						true
				)
	if view_offset == 0:
		_draw_cursor_on(overlay)


func _draw_row_background(
		view_row: int,
		cols: int,
		fg_colors: PackedColorArray,
		bg_colors: PackedColorArray,
		attrs: PackedByteArray,
		base: int
) -> void:
	var cell := _cell_size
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
			draw_rect(
					Rect2(
							Vector2(run_start * cell.x, view_row * cell.y),
							Vector2((col - run_start) * cell.x, cell.y)
				),
					bg,
					true
			)


func _combined_cell_at(local_pos: Vector2) -> Vector2i:
	var cell := cell_at_local_position(local_pos)
	if cell.x < 0 or buffer == null:
		return Vector2i(-1, -1)
	var history := buffer.get_history()
	return Vector2i(cell.x, history.count - view_offset + cell.y)


func _selection_bounds() -> Array[Vector2i]:
	if (
			_sel_anchor.y < _sel_focus.y
			or (_sel_anchor.y == _sel_focus.y and _sel_anchor.x <= _sel_focus.x)
	):
		return [_sel_anchor, _sel_focus]
	return [_sel_focus, _sel_anchor]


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


func _has_visible_spans() -> bool:
	return view_offset == 0 and not _span_renderer.is_empty()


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
	var cell := _cell_size
	var row_y := view_row * cell.y
	var baseline_y := row_y + _ascent
	var check_span := _has_visible_spans()
	var col: int = 0
	while col < cols:
		if check_span and _span_renderer.cell_in_span(view_row, col):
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
		var draw_font := _pick_font(code, wide, bold, italic)
		var gx := col * cell.x
		if wide:
			gx += _wide_center_offset(code, draw_font)
		draw_font.draw_char(canvas_item, Vector2(gx, baseline_y), code, font_size, fg)
		if (attr & (TerminalBuffer.ATTR_UNDERLINE | TerminalBuffer.ATTR_STRIKETHROUGH)) != 0:
			_draw_text_decorations(col * cell.x, row_y, cell.x * (2.0 if wide else 1.0), fg, attr)
		col += 1


func _draw_powerline_glyph(code: int, x0: float, y0: float, cell: Vector2, fg: Color) -> bool:
	if code != 0xE0B0 and code != 0xE0B2 and code != 0xE0B4 and code != 0xE0B6:
		return false
	var x1 := x0 + cell.x
	var y1 := y0 + cell.y
	var ry := cell.y * 0.5
	var cy := y0 + ry
	if code == 0xE0B0:
		draw_colored_polygon(PackedVector2Array([
			Vector2(x0 - 0.5, y0),
			Vector2(x1, cy),
			Vector2(x0 - 0.5, y1),
		]), fg)
		return true
	if code == 0xE0B2:
		draw_colored_polygon(PackedVector2Array([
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
	draw_colored_polygon(pts, fg)
	return true


func _draw_text_decorations(x: float, y: float, span_w: float, fg: Color, attr: int) -> void:
	if (attr & TerminalBuffer.ATTR_UNDERLINE) != 0:
		draw_rect(Rect2(Vector2(x, y + _cell_size.y - 1.0), Vector2(span_w, 1.0)), fg, true)
	if (attr & TerminalBuffer.ATTR_STRIKETHROUGH) != 0:
		draw_rect(Rect2(Vector2(x, y + _cell_size.y * 0.52), Vector2(span_w, 1.0)), fg, true)


func _draw_cursor_on(
		overlay: Control
) -> void:
	if not cursor_visible or not _cursor_on:
		return
	var cols := buffer.cols
	var rows := buffer.rows
	var chars := buffer.get_chars()
	var fg_colors := buffer.get_fg_colors()
	var bg_colors := buffer.get_bg_colors()
	var attrs := buffer.get_attrs()
	var col := mini(buffer.cursor_col, cols - 1)
	var row := mini(buffer.cursor_row, rows - 1)
	var cell := _cell_size
	var index := buffer.get_row_base(row) + col
	var attr := attrs[index]
	var code := chars[index]
	var wide := (attr & TerminalBuffer.ATTR_WIDE) != 0 and code > 0
	var cursor_rect := Rect2i(col, row, 2 if wide else 1, 1)
	if _span_renderer.intersects_rect(cursor_rect):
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
	var draw_font := _pick_font(
			code,
			wide,
			(attr & TerminalBuffer.ATTR_BOLD) != 0,
			(attr & TerminalBuffer.ATTR_ITALIC) != 0
	)
	var gx := col * cell.x
	if wide:
		gx += _wide_center_offset(code, draw_font)
	draw_font.draw_char(
			overlay.get_canvas_item(),
			Vector2(gx, row * cell.y + _ascent),
			code,
			font_size,
			text_color
	)


func _draw_grid(cols: int, rows: int) -> void:
	var grid_width := cols * _cell_size.x
	var grid_height := rows * _cell_size.y
	var max_x := maxf(minf(grid_width, size.x - 1.0), 0.5)
	var max_y := maxf(minf(grid_height, size.y - 1.0), 0.5)
	for col in range(cols + 1):
		var x := clampf(col * _cell_size.x, 0.5, max_x)
		for segment in _vertical_grid_segments(col, max_y):
			draw_line(Vector2(x, segment.x), Vector2(x, segment.y), DEBUG_GRID_COLOR)
	for row in range(rows + 1):
		var y := clampf(row * _cell_size.y, 0.5, max_y)
		for segment in _horizontal_grid_segments(row, max_x):
			draw_line(Vector2(segment.x, y), Vector2(segment.y, y), DEBUG_GRID_COLOR)


func _vertical_grid_segments(col: int, max_y: float) -> Array[Vector2]:
	var segments: Array[Vector2] = [Vector2(0.0, max_y)]
	if view_offset != 0:
		return segments
	for rect in _span_renderer.span_rects:
		if col <= rect.position.x or col >= rect.end.x:
			continue
		segments = _subtract_interval(
				segments, rect.position.y * _cell_size.y, rect.end.y * _cell_size.y
		)
	return segments


func _horizontal_grid_segments(row: int, max_x: float) -> Array[Vector2]:
	var segments: Array[Vector2] = [Vector2(0.0, max_x)]
	if view_offset != 0:
		return segments
	for rect in _span_renderer.span_rects:
		if row <= rect.position.y or row >= rect.end.y:
			continue
		segments = _subtract_interval(
				segments, rect.position.x * _cell_size.x, rect.end.x * _cell_size.x
		)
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


func _pick_font(code: int, wide: bool, bold: bool, italic: bool = false) -> Font:
	if wide and cjk_font != null and _cjk_has_char(code):
		return _pick_cjk_font(bold, italic)
	return _pick_latin_font(bold, italic)


func _pick_cjk_font(bold: bool, italic: bool) -> Font:
	if bold and italic and _bold_italic_cjk_font != null:
		return _bold_italic_cjk_font
	if bold and _bold_cjk_font != null:
		return _bold_cjk_font
	if italic and _italic_cjk_font != null:
		return _italic_cjk_font
	return cjk_font


func _pick_latin_font(bold: bool, italic: bool) -> Font:
	if bold and italic and _bold_italic_font != null:
		return _bold_italic_font
	if bold and _bold_font != null:
		return _bold_font
	if italic and _italic_font != null:
		return _italic_font
	return font


func _cjk_has_char(code: int) -> bool:
	var cached: Variant = _cjk_hit_cache.get(code)
	if cached != null:
		return bool(cached)
	var hit := cjk_font.has_char(code)
	if _cjk_hit_cache.size() >= GLYPH_CACHE_LIMIT:
		_cjk_hit_cache.clear()
	_cjk_hit_cache[code] = hit
	return hit


func _wide_center_offset(code: int, draw_font: Font) -> float:
	var key := (draw_font.get_instance_id() << 21) | (code & 0x1FFFFF)
	var cached: Variant = _wide_offset_cache.get(key)
	if cached != null:
		return float(cached)
	var glyph_width := draw_font.get_char_size(code, font_size).x
	var offset: float = 0.0
	var double_w := _cell_size.x * 2.0
	if glyph_width > 0.0 and glyph_width < double_w:
		offset = (double_w - glyph_width) * 0.5
	if _wide_offset_cache.size() >= GLYPH_CACHE_LIMIT:
		_wide_offset_cache.clear()
	_wide_offset_cache[key] = offset
	return offset


func _ensure_font() -> void:
	if font == null:
		if _shared_font == null:
			_shared_font = _load_bundled_nerd_font()
			if _shared_font == null:
				var system_font := SystemFont.new()
				system_font.font_names = PackedStringArray(FALLBACK_FONTS)
				_shared_font = system_font
		font = _shared_font
	if cjk_font == null:
		if _shared_cjk_font == null:
			var cjk_system_font := SystemFont.new()
			cjk_system_font.font_names = PackedStringArray(CJK_FALLBACK_FONTS)
			_shared_cjk_font = cjk_system_font
		cjk_font = _shared_cjk_font


func _refresh_metrics() -> void:
	if font == null:
		return
	if font == _metrics_font and cjk_font == _metrics_cjk_font and font_size == _metrics_font_size:
		return
	_metrics_font = font
	_metrics_cjk_font = cjk_font
	_metrics_font_size = font_size
	_has_nerd_font_cached = -1
	_cjk_hit_cache.clear()
	_wide_offset_cache.clear()
	var char_width := font.get_char_size("M".unicode_at(0), font_size).x
	_cell_size.x = maxf(ceilf(char_width), 1.0)
	_cell_size.y = maxf(ceilf(font.get_height(font_size)), 1.0)
	_ascent = font.get_ascent(font_size)
	var base_vars := _get_shared_style_fonts(font)
	_bold_font = base_vars[0]
	_italic_font = base_vars[1]
	_bold_italic_font = base_vars[2]
	_ui_font = null
	if cjk_font != null:
		var cjk_vars := _get_shared_variations(cjk_font)
		_bold_cjk_font = cjk_vars[0]
		_italic_cjk_font = cjk_vars[1]
		_bold_italic_cjk_font = cjk_vars[2]
	else:
		_bold_cjk_font = null
		_italic_cjk_font = null
		_bold_italic_cjk_font = null
	_span_renderer.configure(font, cjk_font, font_size, _cell_size, _pick_font)


func _load_bundled_nerd_font() -> Font:
	for font_path in BUNDLED_NERD_FONTS:
		if ResourceLoader.exists(font_path):
			var loaded := ResourceLoader.load(font_path) as Font
			if loaded != null:
				return loaded
	return null


func get_ui_font() -> Font:
	_ensure_font()
	if _ui_font == null and font != null:
		_ui_font = FontVariation.new()
		_ui_font.base_font = font
		if cjk_font != null:
			_ui_font.fallbacks = [cjk_font]
	return _ui_font if _ui_font != null else font


func _sync_grid_to_size() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_refresh_metrics()
	var new_cols := maxi(int(floor(size.x / _cell_size.x)), 1)
	var new_rows := maxi(int(floor(size.y / _cell_size.y)), 1)
	if buffer == null:
		buffer = TerminalBuffer.new(new_cols, new_rows, scrollback_lines)
	else:
		buffer.resize(new_cols, new_rows)
	if auto_scroll:
		_set_view_offset(0)
	else:
		_set_view_offset(clampi(view_offset, 0, buffer.get_history().count))
	_queue_full_redraw()


func _set_view_offset(value: int) -> void:
	if view_offset == value:
		return
	view_offset = value
	scroll_changed.emit(view_offset)


func _clamp_view_offset() -> void:
	if buffer == null:
		_set_view_offset(0)
		return
	_set_view_offset(clampi(view_offset, 0, buffer.get_history().count))


func _history_pushed() -> int:
	if buffer == null:
		return 0
	return buffer.get_history().pushed


func _history_count() -> int:
	if buffer == null:
		return 0
	return buffer.get_history().count


func _after_write(history_before: int, count_before: int) -> void:
	var history := buffer.get_history()
	var added := history.pushed - history_before
	var evicted := maxi(added - (history.count - count_before), 0)
	if evicted > 0 and has_selection():
		_sel_anchor.y -= evicted
		_sel_focus.y -= evicted
		if _sel_anchor.y < 0 or _sel_focus.y < 0:
			clear_selection()
	if auto_scroll:
		_set_view_offset(0)
	elif added > 0:
		_set_view_offset(mini(view_offset + added, history.count))
	_restart_cursor_blink()
	_queue_full_redraw()


func _restart_cursor_blink() -> void:
	if not cursor_visible:
		return
	_cursor_on = true
	if _blink_timer != null and is_visible_in_tree():
		_blink_timer.start()


func _on_blink_timeout() -> void:
	if not is_visible_in_tree():
		return
	_cursor_on = not _cursor_on
	_queue_overlay_redraw()


func _queue_overlay_redraw() -> void:
	if _overlay != null:
		_overlay.queue_redraw()


func _queue_full_redraw() -> void:
	queue_redraw()
	_queue_overlay_redraw()


class Overlay:
	extends Control

	var owner_view: TerminalView


	func _draw() -> void:
		if owner_view != null:
			owner_view._draw_overlay(self)
