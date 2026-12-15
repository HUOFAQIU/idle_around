class_name TerminalView
extends Control

signal selection_copied(text: String)
signal scroll_changed(offset: int)

const CURSOR_BLINK_INTERVAL: float = 0.5
const DEBUG_GRID_COLOR: Color = Color(1.0, 1.0, 1.0, 0.05)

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

var _font_cache := TerminalFontCache.new()
var _row_renderer := TerminalRowRenderer.new()
var _selection := TerminalSelection.new()
var _span_renderer := TerminalSpanRenderer.new()
var _ansi_parser: TerminalAnsiParser
var _cursor_on: bool = true
var _blink_timer: Timer
var _overlay: Overlay
var _counted_instance: bool = false


func _enter_tree() -> void:
	if not _counted_instance:
		_counted_instance = true
		TerminalFontCache.register_instance()


func _ready() -> void:
	clip_contents = true
	_ensure_font()
	_refresh_metrics()
	_row_renderer.configure(self, _font_cache, _span_renderer)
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
		TerminalFontCache.unregister_instance()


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
	if _selection.selecting and event is InputEventMouseMotion:
		_handle_selection_motion(event)
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and key.ctrl_pressed and key.keycode == KEY_C and has_selection():
			copy_selection()
			accept_event()


func _handle_selection_motion(event: InputEventMouseMotion) -> void:
	var cell := _combined_cell_at(event.position)
	if _selection.update_focus(cell):
		_queue_overlay_redraw()


func _draw() -> void:
	if buffer == null:
		return
	if not transparent_background:
		draw_rect(Rect2(Vector2.ZERO, size), TerminalPalette.DEFAULT_BG_COLOR, true)
	_clamp_view_offset()
	_row_renderer.draw_rows(buffer, view_offset)
	if view_offset == 0:
		_span_renderer.draw_spans(self)
	if debug_grid:
		_row_renderer.draw_grid(buffer.cols, buffer.rows, view_offset, DEBUG_GRID_COLOR)


func has_selection() -> bool:
	return _selection.has_selection()


func clear_selection() -> void:
	if _selection.clear():
		_queue_overlay_redraw()


func copy_selection() -> bool:
	var selected := get_selected_text()
	if selected.is_empty():
		return false
	DisplayServer.clipboard_set(selected)
	selection_copied.emit(selected)
	return true


func get_selected_text() -> String:
	return _selection.get_selected_text(buffer)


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
	_refresh_metrics()
	return _font_cache.has_nerd_font()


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
	var cell := _font_cache.cell_size
	custom_minimum_size = Vector2(cols * cell.x, rows * cell.y)
	_queue_full_redraw()
	return Vector2i(cols, rows)


func get_cell_size() -> Vector2:
	return _font_cache.cell_size


func get_grid_size() -> Vector2i:
	if buffer == null:
		return Vector2i.ZERO
	return Vector2i(buffer.cols, buffer.rows)


func cell_at_local_position(local_position: Vector2) -> Vector2i:
	var cell := _font_cache.cell_size
	if buffer == null or cell.x <= 0.0 or cell.y <= 0.0:
		return Vector2i(-1, -1)
	var col := int(floor(local_position.x / cell.x))
	var row := int(floor(local_position.y / cell.y))
	if col < 0 or row < 0 or col >= buffer.cols or row >= buffer.rows:
		return Vector2i(-1, -1)
	return Vector2i(col, row)


func get_ui_font() -> Font:
	_ensure_font()
	_refresh_metrics()
	return _font_cache.get_ui_font()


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
		if _selection.begin_at(_combined_cell_at(button.position)):
			_queue_overlay_redraw()
	elif _selection.end_drag():
		_queue_overlay_redraw()


func _combined_cell_at(local_pos: Vector2) -> Vector2i:
	var cell := cell_at_local_position(local_pos)
	if cell.x < 0 or buffer == null:
		return Vector2i(-1, -1)
	var history := buffer.get_history()
	return Vector2i(cell.x, history.count - view_offset + cell.y)


func _draw_overlay(overlay: Control) -> void:
	if buffer == null:
		return
	_clamp_view_offset()
	_selection.draw_selection(overlay, buffer, view_offset, _font_cache.cell_size)
	if view_offset == 0 and cursor_visible and _cursor_on:
		_selection.draw_cursor(overlay, buffer, _font_cache, _span_renderer)


func _ensure_font() -> void:
	_font_cache.ensure_fonts(font, cjk_font)
	font = _font_cache.font
	cjk_font = _font_cache.cjk_font


func _refresh_metrics() -> void:
	if _font_cache.refresh_metrics(font, cjk_font, font_size):
		_span_renderer.configure(
				font, cjk_font, font_size, _font_cache.cell_size, _font_cache.pick_font
		)


func _sync_grid_to_size() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_refresh_metrics()
	var cell := _font_cache.cell_size
	var new_cols := maxi(int(floor(size.x / cell.x)), 1)
	var new_rows := maxi(int(floor(size.y / cell.y)), 1)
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
	_selection.on_history_evicted(evicted)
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
