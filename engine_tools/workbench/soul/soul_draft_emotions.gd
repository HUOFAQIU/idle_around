@tool
class_name SoulDraftEmotions
extends RefCounted

signal changed
signal insert_requested(token: String)

const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.68, 0.76, 0.86, 1.0)
const HINT_COLOR := Color(0.58, 0.72, 0.84, 1.0)
const CHIP_OFF_BG := Color(0.16, 0.19, 0.24, 1.0)
const CHIP_ON_BG := Color(0.16, 0.23, 0.31, 1.0)
const CHIP_OFF_TEXT := Color(0.72, 0.76, 0.84, 1.0)
const CHIP_DISABLED_TEXT := Color(0.42, 0.46, 0.52, 1.0)
const ROW_BG := Color(0.14, 0.17, 0.22, 0.92)
const ROW_BORDER := Color(0.24, 0.30, 0.38, 1.0)

var body: TextEdit
var _syncing: bool = false
var emotion_ranges: Dictionary = {}
var _emotion_header_label: Label
var _emotion_chips: Dictionary = {}
var _emotion_rows_box: VBoxContainer


static func _emotion_step(emo_id: StringName) -> float:
	match emo_id:
		&"cooldown", &"charge", &"haste", &"slow", &"sluggish", &"swift", &"freeze":
			return 0.1
		_:
			return 1.0


static func _default_emotion_bounds(emo_id: StringName) -> Vector2:
	match emo_id:
		&"cooldown":
			return Vector2(4.0, 1.5)
		&"cast_times":
			return Vector2(1.0, 3.0)
		&"damage":
			return Vector2(10.0, 50.0)
		&"burn", &"poison":
			return Vector2(2.0, 10.0)
		&"shield", &"heal":
			return Vector2(10.0, 40.0)
		&"regen":
			return Vector2(1.0, 6.0)
		&"max_health":
			return Vector2(20.0, 100.0)
		&"crit_chance":
			return Vector2(5.0, 30.0)
		_:
			return Vector2(1.0, 3.0)


static func _emotion_color(emo_id: StringName) -> Color:
	var label := SoulEmotion.display_name(emo_id)
	if GameColors.STATUS.has(label):
		return GameColors.status_color(label)
	match emo_id:
		&"cooldown":
			return GameTheme.INFO
		&"cast_times":
			return GameTheme.WARNING
		&"max_health":
			return GameColors.HEAL
		&"crit_chance":
			return GameColors.CRIT
		_:
			return TITLE_COLOR


func build_emotion_editor(parent: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	parent.add_child(bar)

	_emotion_header_label = Label.new()
	_emotion_header_label.text = "情绪区间（0 / %d）" % SoulEmotion.MAX_TYPES
	_emotion_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_emotion_header_label)

	var extract_btn := Button.new()
	extract_btn.text = "从正文提取"
	extract_btn.focus_mode = Control.FOCUS_NONE
	extract_btn.pressed.connect(_on_extract_emotions_pressed)
	bar.add_child(extract_btn)

	var clear_btn := Button.new()
	clear_btn.text = "清空"
	clear_btn.focus_mode = Control.FOCUS_NONE
	clear_btn.pressed.connect(_on_clear_emotions_pressed)
	bar.add_child(clear_btn)

	var chips_flow := HFlowContainer.new()
	chips_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips_flow.add_theme_constant_override("h_separation", 4)
	chips_flow.add_theme_constant_override("v_separation", 4)
	parent.add_child(chips_flow)

	_emotion_chips.clear()
	for emo_id in SoulEmotion.IDS:
		var chip := Button.new()
		chip.text = SoulEmotion.display_name(emo_id)
		chip.toggle_mode = true
		chip.focus_mode = Control.FOCUS_NONE
		chip.add_theme_font_size_override("font_size", 12)
		chip.toggled.connect(_on_emotion_chip_toggled.bind(emo_id))
		chips_flow.add_child(chip)
		_emotion_chips[emo_id] = chip

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	_emotion_rows_box = VBoxContainer.new()
	_emotion_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_emotion_rows_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_emotion_rows_box)


func _on_emotion_chip_toggled(pressed: bool, emo_id: StringName) -> void:
	if _syncing:
		return
	if pressed:
		if not emotion_ranges.has(emo_id):
			if emotion_ranges.size() >= SoulEmotion.MAX_TYPES:
				sync_emotion_chips()
				return
			emotion_ranges[emo_id] = _default_emotion_bounds(emo_id)
	else:
		emotion_ranges.erase(emo_id)
	sync_emotion_chips()
	rebuild_emotion_rows()
	changed.emit()


func _on_extract_emotions_pressed() -> void:
	var rx := RegEx.new()
	rx.compile("\\{([a-zA-Z0-9_]+)\\}")
	var added := false
	for m in rx.search_all(body.text):
		if emotion_ranges.size() >= SoulEmotion.MAX_TYPES:
			break
		var emo_id := StringName(m.get_string(1))
		if SoulEmotion.is_valid(emo_id) and not emotion_ranges.has(emo_id):
			emotion_ranges[emo_id] = _default_emotion_bounds(emo_id)
			added = true
	if added:
		sync_emotion_chips()
		rebuild_emotion_rows()
		changed.emit()


func _on_clear_emotions_pressed() -> void:
	if emotion_ranges.is_empty():
		return
	emotion_ranges.clear()
	sync_emotion_chips()
	rebuild_emotion_rows()
	changed.emit()


func sync_emotion_chips() -> void:
	var was_syncing := _syncing
	_syncing = true
	var count := emotion_ranges.size()
	var at_limit := count >= SoulEmotion.MAX_TYPES
	if _emotion_header_label != null:
		_emotion_header_label.text = "情绪区间（%d / %d）" % [count, SoulEmotion.MAX_TYPES]
		if at_limit:
			_emotion_header_label.add_theme_color_override("font_color", TITLE_COLOR)
		else:
			_emotion_header_label.remove_theme_color_override("font_color")
	for emo_id in _emotion_chips:
		var chip := _emotion_chips[emo_id] as Button
		if chip == null:
			continue
		var active := emotion_ranges.has(emo_id)
		var locked := at_limit and not active
		chip.disabled = locked
		chip.tooltip_text = ("已达上限（最多 %d 个情绪）" % SoulEmotion.MAX_TYPES) if locked else ""
		chip.set_pressed_no_signal(active)
		_apply_chip_style(chip, active, _emotion_color(emo_id))
	_syncing = was_syncing


func _apply_chip_style(chip: Button, active: bool, accent: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = CHIP_ON_BG if active else CHIP_OFF_BG
	sb.border_color = accent if active else ROW_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	chip.add_theme_stylebox_override("normal", sb)
	chip.add_theme_stylebox_override("hover", sb)
	chip.add_theme_stylebox_override("pressed", sb)
	chip.add_theme_stylebox_override("hover_pressed", sb)
	chip.add_theme_stylebox_override("disabled", sb)
	var text_col := accent if active else CHIP_OFF_TEXT
	chip.add_theme_color_override("font_color", text_col)
	chip.add_theme_color_override("font_hover_color", accent if active else TITLE_COLOR)
	chip.add_theme_color_override("font_pressed_color", accent)
	chip.add_theme_color_override("font_hover_pressed_color", accent)
	chip.add_theme_color_override("font_disabled_color", CHIP_DISABLED_TEXT)


func rebuild_emotion_rows() -> void:
	if _emotion_rows_box == null:
		return
	for child in _emotion_rows_box.get_children():
		_emotion_rows_box.remove_child(child)
		child.queue_free()

	if emotion_ranges.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "点击上方标签启用情绪区间，或点「从正文提取」自动识别正文中的 {cooldown} / {damage} 等占位符"
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", HINT_COLOR)
		_emotion_rows_box.add_child(empty_lbl)
		return

	for emo_id in SoulEmotion.ordered_ids(emotion_ranges):
		var bounds_var: Variant = emotion_ranges.get(emo_id, null)
		if not (bounds_var is Vector2):
			continue
		_emotion_rows_box.add_child(_create_emotion_row(emo_id, bounds_var as Vector2))


func _create_emotion_row(emo_id: StringName, span: Vector2) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROW_BG
	sb.border_color = ROW_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	card.add_child(row)

	var accent := _emotion_color(emo_id)
	var bar := ColorRect.new()
	bar.color = accent
	bar.custom_minimum_size = Vector2(5, 20)
	row.add_child(bar)

	var name_lbl := Label.new()
	name_lbl.text = SoulEmotion.display_name(emo_id)
	name_lbl.custom_minimum_size = Vector2(74, 0)
	name_lbl.add_theme_color_override("font_color", accent)
	row.add_child(name_lbl)

	var min_pct := Label.new()
	min_pct.text = "0%"
	min_pct.add_theme_font_size_override("font_size", 11)
	min_pct.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(min_pct)

	var step_val := _emotion_step(emo_id)
	var min_spin := _make_bound_spin(span.x, step_val)
	min_spin.value_changed.connect(func(v: float) -> void:
		var cur := emotion_ranges.get(emo_id, span) as Vector2
		emotion_ranges[emo_id] = Vector2(v, cur.y)
		changed.emit()
	)
	row.add_child(min_spin)

	var tilde := Label.new()
	tilde.text = "~"
	row.add_child(tilde)

	var max_pct := Label.new()
	max_pct.text = "100%"
	max_pct.add_theme_font_size_override("font_size", 11)
	max_pct.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(max_pct)

	var max_spin := _make_bound_spin(span.y, step_val)
	max_spin.value_changed.connect(func(v: float) -> void:
		var cur := emotion_ranges.get(emo_id, span) as Vector2
		emotion_ranges[emo_id] = Vector2(cur.x, v)
		changed.emit()
	)
	row.add_child(max_spin)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	_add_emotion_actions(row, emo_id)
	return card


func _add_emotion_actions(row: HBoxContainer, emo_id: StringName) -> void:
	var token := "{%s}" % String(emo_id)
	var insert_btn := Button.new()
	insert_btn.text = "插{}"
	insert_btn.focus_mode = Control.FOCUS_NONE
	insert_btn.tooltip_text = "在正文光标处插入 %s" % token
	insert_btn.pressed.connect(func() -> void: insert_requested.emit(token))
	row.add_child(insert_btn)

	var remove_btn := Button.new()
	remove_btn.text = "×"
	remove_btn.focus_mode = Control.FOCUS_NONE
	remove_btn.custom_minimum_size = Vector2(26, 0)
	remove_btn.pressed.connect(func() -> void:
		emotion_ranges.erase(emo_id)
		sync_emotion_chips()
		rebuild_emotion_rows()
		changed.emit()
	)
	row.add_child(remove_btn)


func _make_bound_spin(initial_val: float, step_val: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = 0.0
	spin.max_value = 9999.0
	spin.allow_greater = true
	spin.step = step_val
	spin.update_on_text_changed = true
	spin.custom_minimum_size = Vector2(72, 0)
	spin.value = initial_val
	return spin


func format_emotion_ranges_line() -> String:
	var parts := PackedStringArray()
	for emo_id in SoulEmotion.ordered_ids(emotion_ranges):
		var bounds_var: Variant = emotion_ranges.get(emo_id, null)
		if bounds_var is Vector2:
			var span := bounds_var as Vector2
			parts.append(
					"%s: %s~%s"
					% [
						SoulEmotion.display_name(emo_id),
						TooltipText.format_number(span.x),
						TooltipText.format_number(span.y),
				]
			)
	return ", ".join(parts)
