class_name TerminalStatusBar
extends HBoxContainer

signal tab_selected(index: int)
signal tick_requested

const BAR_HEIGHT: float = 24.0
const TAB_FONT_SIZE: int = 12

var _tab_buttons: Array[Button] = []
var _active_tab: int = 0
var _slot_label: Label
var _status_label: Label
var _scroll_pill: PanelContainer
var _scroll_label: Label
var _clock_label: Label
var _timer: Timer
var _ui_font: Font


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _timer != null:
		if is_visible_in_tree():
			refresh_clock()
			_timer.start()
		else:
			_timer.stop()


func setup(tab_names: Array[String], initial_session: String, ui_font: Font = null) -> void:
	_ui_font = ui_font
	custom_minimum_size = Vector2(0.0, BAR_HEIGHT)
	add_theme_constant_override("separation", 4)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_tab_buttons.clear()

	for idx in tab_names.size():
		var btn := _make_tab_button("%d %s" % [idx, tab_names[idx]], idx)
		add_child(btn)
		_tab_buttons.append(btn)

	var slot_pill := _make_pill(
			initial_session,
			TerminalPalette.color(4),
			TerminalPalette.DEFAULT_BG_COLOR
	)
	_slot_label = slot_pill.get_child(0) as Label
	add_child(slot_pill)

	var status_pill := _make_pill("就绪", TerminalPalette.color(0), TerminalPalette.color(8))
	_status_label = status_pill.get_child(0) as Label
	add_child(status_pill)

	_scroll_pill = _make_pill("", TerminalPalette.color(3), TerminalPalette.DEFAULT_BG_COLOR)
	_scroll_label = _scroll_pill.get_child(0) as Label
	_scroll_pill.visible = false
	add_child(_scroll_pill)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(spacer)

	var clock_pill := _make_pill(
			_clock_text(),
			TerminalPalette.color(5),
			TerminalPalette.DEFAULT_BG_COLOR
	)
	_clock_label = clock_pill.get_child(0) as Label
	add_child(clock_pill)

	set_active_tab(0)

	if _timer == null:
		_timer = Timer.new()
		_timer.wait_time = 1.0
		_timer.autostart = is_visible_in_tree()
		_timer.timeout.connect(_on_timer_timeout)
		add_child(_timer)


func set_active_tab(index: int) -> void:
	_active_tab = clampi(index, 0, maxi(_tab_buttons.size() - 1, 0))
	for i in _tab_buttons.size():
		_apply_tab_style(_tab_buttons[i], i == _active_tab)


func get_active_tab() -> int:
	return _active_tab


func set_session_text(text: String) -> void:
	if _slot_label != null and _slot_label.text != text:
		_slot_label.text = text


func set_status_text(text: String, color: Color) -> void:
	if _status_label == null:
		return
	if _status_label.text != text:
		_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)


func set_scroll_offset(offset: int) -> void:
	if _scroll_pill == null or _scroll_label == null:
		return
	var show_badge := offset > 0
	if _scroll_pill.visible != show_badge:
		_scroll_pill.visible = show_badge
	if show_badge:
		var text := "↑ %d 行" % offset
		if _scroll_label.text != text:
			_scroll_label.text = text


func refresh_clock() -> void:
	if _clock_label == null:
		return
	var text := _clock_text()
	if _clock_label.text != text:
		_clock_label.text = text


func _on_timer_timeout() -> void:
	if not is_visible_in_tree():
		return
	refresh_clock()
	tick_requested.emit()


func _make_tab_button(label_text: String, idx: int) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", TAB_FONT_SIZE)
	if _ui_font != null:
		btn.add_theme_font_override("font", _ui_font)
	btn.pressed.connect(func() -> void: tab_selected.emit(idx))
	return btn


func _apply_tab_style(btn: Button, active: bool) -> void:
	var bg := TerminalPalette.color(2) if active else TerminalPalette.color(0)
	var fg := TerminalPalette.DEFAULT_BG_COLOR if active else TerminalPalette.color(7)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = TerminalPalette.color(2) if active else TerminalPalette.color(8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)


func _make_pill(text: String, bg: Color, fg: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	panel.add_theme_stylebox_override("panel", sb)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", TAB_FONT_SIZE)
	if _ui_font != null:
		label.add_theme_font_override("font", _ui_font)
	label.add_theme_color_override("font_color", fg)
	panel.add_child(label)
	return panel


static func _clock_text() -> String:
	return Time.get_time_string_from_system().left(5)
