class_name WorkbenchToastHost
extends Control

const ThemeLib := preload("res://engine_tools/workbench/ui/workbench_theme.gd")

const MAX_TOASTS: int = 4
const DEFAULT_DURATION: float = 2.6

var _stack: VBoxContainer
var _entries: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 90

	_stack = VBoxContainer.new()
	_stack.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_stack.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_stack.offset_right = -14
	_stack.offset_bottom = -54
	_stack.offset_left = -430
	_stack.offset_top = -320
	_stack.alignment = BoxContainer.ALIGNMENT_END
	_stack.add_theme_constant_override("separation", 6)
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stack)


func _process(delta: float) -> void:
	if _entries.is_empty():
		return
	var dt := minf(delta, 0.05)
	var i := _entries.size() - 1
	while i >= 0:
		var item: Dictionary = _entries[i]
		var remaining := float(item["remaining"]) - dt
		item["remaining"] = remaining
		var card := item["card"] as Control
		if card == null or not is_instance_valid(card):
			_entries.remove_at(i)
		elif remaining <= 0.0:
			card.queue_free()
			_entries.remove_at(i)
		elif remaining < 0.35:
			card.modulate.a = clampf(remaining / 0.35, 0.0, 1.0)
		i -= 1


func push(
		msg: String,
		kind: String = "ok",
		duration: float = DEFAULT_DURATION,
		action_label: String = "",
		action_cb: Callable = Callable()
) -> void:
	if _stack == null or msg.strip_edges().is_empty():
		return

	while _entries.size() >= MAX_TOASTS:
		var oldest: Dictionary = _entries[0]
		var old_card := oldest["card"] as Control
		if old_card != null and is_instance_valid(old_card):
			old_card.queue_free()
		_entries.remove_at(0)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ThemeLib.make_toast_style(kind))
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	card.add_child(hbox)

	var lbl := Label.new()
	lbl.text = msg
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.custom_minimum_size = Vector2(220, 0)
	lbl.add_theme_font_size_override("font_size", 13)
	var text_col := ThemeLib.TEXT_COLOR
	if kind == "warn":
		text_col = ThemeLib.WARN_COLOR
	elif kind == "error":
		text_col = ThemeLib.ERR_COLOR
	lbl.add_theme_color_override("font_color", text_col)
	hbox.add_child(lbl)

	if not action_label.is_empty() and action_cb.is_valid():
		var action_btn := Button.new()
		action_btn.text = action_label
		action_btn.focus_mode = Control.FOCUS_NONE
		ThemeLib.apply_chip_button_style(action_btn, ThemeLib.ACTIVE_TAB_COLOR)
		action_btn.pressed.connect(func() -> void:
			action_cb.call()
			_dismiss_card(card)
		)
		hbox.add_child(action_btn)

	_stack.add_child(card)
	_entries.append({
		"card": card,
		"remaining": maxf(duration, 0.8),
	})


func _dismiss_card(card: Control) -> void:
	for i in range(_entries.size() - 1, -1, -1):
		if _entries[i]["card"] == card:
			_entries.remove_at(i)
	if is_instance_valid(card):
		card.queue_free()
