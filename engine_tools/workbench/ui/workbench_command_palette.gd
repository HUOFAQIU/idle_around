class_name WorkbenchCommandPalette
extends Control

const ThemeLib := preload("res://engine_tools/workbench/ui/workbench_theme.gd")

const MAX_RESULTS: int = 12

var _provider: Callable
var _all_items: Array[Dictionary] = []
var _filtered: Array[Dictionary] = []
var _selected_idx: int = 0

var _search_edit: LineEdit
var _scroll: ScrollContainer
var _list_box: VBoxContainer
var _count_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	z_index = 100
	_build_ui()


func setup(provider: Callable) -> void:
	_provider = provider


func open() -> void:
	_all_items.clear()
	if _provider.is_valid():
		var fetched: Variant = _provider.call()
		if fetched is Array:
			for raw in fetched:
				if raw is Dictionary:
					_all_items.append(raw)
	visible = true
	_search_edit.text = ""
	_selected_idx = 0
	_refresh_results()
	_search_edit.grab_focus()


func close() -> void:
	visible = false
	if _search_edit != null:
		_search_edit.release_focus()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed:
			return
		if ke.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
			return
		if ke.keycode == KEY_K and (ke.ctrl_pressed or ke.meta_pressed):
			close()
			get_viewport().set_input_as_handled()
			return
		if ke.keycode == KEY_DOWN:
			if not _filtered.is_empty():
				_selected_idx = (_selected_idx + 1) % _filtered.size()
				_rebuild_list()
			get_viewport().set_input_as_handled()
			return
		if ke.keycode == KEY_UP:
			if not _filtered.is_empty():
				_selected_idx = (_selected_idx - 1 + _filtered.size()) % _filtered.size()
				_rebuild_list()
			get_viewport().set_input_as_handled()
			return
		if ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
			_execute_selected()
			get_viewport().set_input_as_handled()
			return


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.05, 0.56)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				close()
	)
	add_child(backdrop)

	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	card.offset_left = -290
	card.offset_right = 290
	card.offset_top = 74
	card.offset_bottom = 490
	card.add_theme_stylebox_override("panel", ThemeLib.make_palette_style())
	add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	card.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	vbox.add_child(top_row)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "搜索页面、怪物、魂灵、魂器、特效 Cue 或快捷动作..."
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(func(_t: String) -> void:
		_selected_idx = 0
		_refresh_results()
	)
	top_row.add_child(_search_edit)

	var esc_badge := Label.new()
	esc_badge.text = "Esc"
	esc_badge.add_theme_font_size_override("font_size", 11)
	esc_badge.add_theme_color_override("font_color", ThemeLib.MUTED_COLOR)
	top_row.add_child(esc_badge)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 3)
	_scroll.add_child(_list_box)

	var footer := HBoxContainer.new()
	vbox.add_child(footer)

	_count_label = Label.new()
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_label.add_theme_font_size_override("font_size", 11)
	_count_label.add_theme_color_override("font_color", ThemeLib.MUTED_COLOR)
	footer.add_child(_count_label)

	var nav_hint := Label.new()
	nav_hint.text = "↑↓ 选择 · Enter 跳转 · Esc 关闭"
	nav_hint.add_theme_font_size_override("font_size", 11)
	nav_hint.add_theme_color_override("font_color", ThemeLib.MUTED_COLOR)
	footer.add_child(nav_hint)


func _refresh_results() -> void:
	var query := _search_edit.text.strip_edges().to_lower()
	var scored: Array[Dictionary] = []

	for item in _all_items:
		var score := _score_item(item, query)
		if score >= 0:
			scored.append({"score": score, "item": item})

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa := int(a["score"])
		var sb := int(b["score"])
		if sa != sb:
			return sa > sb
		return String(a["item"].get("title", "")) < String(b["item"].get("title", ""))
	)

	_filtered.clear()
	for i in range(mini(scored.size(), MAX_RESULTS)):
		_filtered.append(scored[i]["item"] as Dictionary)

	if _selected_idx >= _filtered.size():
		_selected_idx = maxi(0, _filtered.size() - 1)
	_count_label.text = "匹配 %d / %d 项" % [scored.size(), _all_items.size()]
	_rebuild_list()


func _score_item(item: Dictionary, query: String) -> int:
	if query.is_empty():
		return int(item.get("priority", 10))
	var title := String(item.get("title", "")).to_lower()
	var category := String(item.get("category", "")).to_lower()
	var keywords := String(item.get("keywords", "")).to_lower()
	var hay := "%s %s %s" % [title, category, keywords]

	var tokens := query.split(" ", false)
	var total: int = 0
	for tok in tokens:
		if not hay.contains(tok):
			return -1
		if title == tok:
			total += 120
		elif title.begins_with(tok):
			total += 80
		elif title.contains(tok):
			total += 50
		elif keywords.contains(tok):
			total += 30
		else:
			total += 15
	return total + int(item.get("priority", 0))


func _rebuild_list() -> void:
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()

	if _filtered.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "没有找到匹配项，试试输入怪物名、魂灵 ID、Cue 或动作名"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", ThemeLib.MUTED_COLOR)
		_list_box.add_child(empty_lbl)
		return

	var selected_btn: Button = null
	for i in range(_filtered.size()):
		var item: Dictionary = _filtered[i]
		var is_sel := i == _selected_idx
		var row_btn := Button.new()
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.focus_mode = Control.FOCUS_NONE
		row_btn.custom_minimum_size = Vector2(0, 32)
		ThemeLib.apply_tab_button_style(row_btn, is_sel)

		var cat := String(item.get("category", ""))
		var title := String(item.get("title", ""))
		var hint := String(item.get("hint", ""))
		var label_text := "[%s]  %s" % [cat, title] if not cat.is_empty() else title
		if not hint.is_empty():
			label_text += "   ·   %s" % hint
		row_btn.text = label_text

		var idx_capture := i
		row_btn.pressed.connect(func() -> void:
			_selected_idx = idx_capture
			_execute_selected()
		)
		_list_box.add_child(row_btn)
		if is_sel:
			selected_btn = row_btn

	if selected_btn != null and _scroll != null:
		_scroll.ensure_control_visible.call_deferred(selected_btn)


func _execute_selected() -> void:
	if _selected_idx < 0 or _selected_idx >= _filtered.size():
		return
	var item: Dictionary = _filtered[_selected_idx]
	var cb: Variant = item.get("action")
	close()
	if cb is Callable and (cb as Callable).is_valid():
		(cb as Callable).call()
