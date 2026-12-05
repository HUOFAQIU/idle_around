@tool
extends Control

const IO_SCRIPT = preload("res://engine_tools/workbench/soul/soul_studio_io.gd")
const METRICS_SCRIPT = preload("res://engine_tools/workbench/soul/soul_studio_metrics.gd")
const TABS_SCRIPT = preload("res://engine_tools/workbench/soul/soul_studio_tabs.gd")
const RADAR_SCRIPT = preload("res://engine_tools/workbench/soul/soul_range_radar.gd")

var _entries: Array[Dictionary] = []
var _selected_folder: String = ""
var _size_filter: StringName = &""
var _search_text: String = ""
var _emotion_shares: Dictionary = {}
var _emotion_slider_ids: Array[StringName] = []
var _emotion_sliders: Dictionary = {}
var _emotion_value_labels: Dictionary = {}
var _emotion_sliders_built: bool = false
var _syncing_emotion_sliders: bool = false

var _search_edit: LineEdit
var _list_box: VBoxContainer
var _count_label: Label
var _basic_box: VBoxContainer
var _steps_box: VBoxContainer
var _triggers_box: VBoxContainer
var _emotions_box: VBoxContainer
var _tooltip_box: VBoxContainer
var _preview_icon: TextureRect
var _preview_rich: RichTextLabel
var _emotion_header_label: Label
var _emotion_even_btn: Button
var _emotion_zero_btn: Button
var _emotion_sliders_box: VBoxContainer
var _metrics_label: Label
var _range_radar: Control
var _validation_label: Label
var _status_label: Label
var _create_dialog: ConfirmationDialog
var _delete_dialog: ConfirmationDialog
var _new_id_edit: LineEdit
var _new_name_edit: LineEdit
var _new_size_opt: OptionButton


func _ready() -> void:
	_build_ui()
	_reload_souls()


func on_tab_shown() -> void:
	if _list_box != null:
		_reload_souls()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.118, 0.137, 0.176, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	margin.add_child(root_v)

	var main_h := HSplitContainer.new()
	main_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(main_h)

	_build_left_sidebar(main_h)

	var right_split := HSplitContainer.new()
	right_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_h.add_child(right_split)

	_build_center_tabs(right_split)
	_build_right_preview(right_split)
	_build_bottom_bar(root_v)
	_build_create_dialog()
	_build_delete_dialog()


func _build_left_sidebar(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(250, 0)
	parent.add_child(panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pad.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Label.new()
	title.text = "魂灵库"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	head.add_child(title)
	_count_label = Label.new()
	_count_label.modulate = Color(0.7, 0.76, 0.86)
	head.add_child(_count_label)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "搜索魂灵名或 ID..."
	_search_edit.text_changed.connect(func(t: String) -> void:
		_search_text = t.strip_edges().to_lower()
		_rebuild_list()
	)
	v.add_child(_search_edit)

	var new_btn := Button.new()
	new_btn.text = "+ 新建魂灵"
	new_btn.pressed.connect(_open_create_dialog)
	v.add_child(new_btn)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 4)
	v.add_child(filter_row)
	var filter_group := ButtonGroup.new()
	filter_group.allow_unpress = false
	for item in [
		{"label": "全部", "tag": &""},
		{"label": "Small", "tag": &"Soul.tags.Small"},
		{"label": "Medium", "tag": &"Soul.tags.Medium"},
		{"label": "Large", "tag": &"Soul.tags.Large"},
	]:
		var btn := Button.new()
		btn.text = String(item["label"])
		btn.toggle_mode = true
		btn.button_group = filter_group
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tag: StringName = item["tag"]
		btn.button_pressed = tag == _size_filter
		btn.pressed.connect(func() -> void:
			_size_filter = tag
			_rebuild_list()
		)
		filter_row.add_child(btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_box)


func _build_center_tabs(parent: Control) -> void:
	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size = Vector2(560, 0)
	parent.add_child(tabs)

	_basic_box = _make_scroll_tab(tabs, "基础与属性")
	_steps_box = _make_scroll_tab(tabs, "能力 (ABILITY)")
	_triggers_box = _make_scroll_tab(tabs, "光环 (AURA)")
	_emotions_box = _make_scroll_tab(tabs, "情绪区间")
	_tooltip_box = _make_scroll_tab(tabs, "文案块")


func _make_scroll_tab(tabs: TabContainer, tab_name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	scroll.add_child(margin)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	return box


func _build_right_preview(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(390, 0)
	parent.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(pad)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	pad.add_child(v)

	var head := Label.new()
	head.text = "实时预览"
	head.add_theme_font_size_override("font_size", 16)
	v.add_child(head)

	var card := PanelContainer.new()
	var tip_style := StyleBoxFlat.new()
	tip_style.bg_color = GameColors.to_color(GameColors.TOOLTIP_BG)
	tip_style.border_color = GameColors.to_color(GameColors.TOOLTIP_BORDER)
	tip_style.set_border_width_all(1)
	tip_style.content_margin_left = 12.0
	tip_style.content_margin_right = 12.0
	tip_style.content_margin_top = 10.0
	tip_style.content_margin_bottom = 10.0
	card.add_theme_stylebox_override("panel", tip_style)
	v.add_child(card)

	var card_v := VBoxContainer.new()
	card_v.add_theme_constant_override("separation", 6)
	card.add_child(card_v)

	_preview_icon = TextureRect.new()
	_preview_icon.custom_minimum_size = Vector2(40, 40)
	_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card_v.add_child(_preview_icon)

	_preview_rich = RichTextLabel.new()
	_preview_rich.bbcode_enabled = true
	_preview_rich.fit_content = true
	_preview_rich.scroll_active = false
	_preview_rich.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_rich.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_preview_rich.add_theme_font_size_override("normal_font_size", 14)
	card_v.add_child(_preview_rich)

	var emo_head := HBoxContainer.new()
	emo_head.add_theme_constant_override("separation", 6)
	v.add_child(emo_head)

	_emotion_header_label = Label.new()
	_emotion_header_label.text = "情绪模拟"
	_emotion_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emo_head.add_child(_emotion_header_label)

	_emotion_even_btn = Button.new()
	_emotion_even_btn.text = "均分"
	_emotion_even_btn.focus_mode = Control.FOCUS_NONE
	_emotion_even_btn.pressed.connect(_on_emotion_even_pressed)
	emo_head.add_child(_emotion_even_btn)

	_emotion_zero_btn = Button.new()
	_emotion_zero_btn.text = "归零"
	_emotion_zero_btn.focus_mode = Control.FOCUS_NONE
	_emotion_zero_btn.pressed.connect(_on_emotion_zero_pressed)
	emo_head.add_child(_emotion_zero_btn)

	_emotion_sliders_box = VBoxContainer.new()
	_emotion_sliders_box.add_theme_constant_override("separation", 6)
	v.add_child(_emotion_sliders_box)

	v.add_child(HSeparator.new())
	var m_head := Label.new()
	m_head.text = "平衡性自检"
	m_head.add_theme_font_size_override("font_size", 15)
	v.add_child(m_head)

	_metrics_label = Label.new()
	_metrics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_metrics_label)

	_range_radar = RADAR_SCRIPT.new()
	v.add_child(_range_radar)

	_validation_label = Label.new()
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_validation_label)


func _build_bottom_bar(parent: Control) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	parent.add_child(bar)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.text = "就绪 · 修改后点「保存并写入 .tres」"
	bar.add_child(_status_label)

	var del_btn := Button.new()
	del_btn.text = "删除当前魂灵"
	del_btn.modulate = Color(1.0, 0.62, 0.62)
	del_btn.pressed.connect(_open_delete_dialog)
	bar.add_child(del_btn)

	var reload_btn := Button.new()
	reload_btn.text = "刷新魂灵库"
	reload_btn.pressed.connect(_reload_souls)
	bar.add_child(reload_btn)

	var sync_btn := Button.new()
	sync_btn.text = "同步 mod.json"
	sync_btn.pressed.connect(_on_sync_mod_json)
	bar.add_child(sync_btn)

	var save_btn := Button.new()
	save_btn.text = "保存并写入 .tres"
	save_btn.pressed.connect(_on_save_current)
	bar.add_child(save_btn)


func _build_create_dialog() -> void:
	_create_dialog = ConfirmationDialog.new()
	_create_dialog.title = "新建魂灵模板"
	_create_dialog.ok_button_text = "创建并打开"
	_create_dialog.confirmed.connect(_on_create_confirmed)
	add_child(_create_dialog)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	_create_dialog.add_child(grid)

	var l1 := Label.new()
	l1.text = "目录 ID (snake_case)"
	grid.add_child(l1)
	_new_id_edit = LineEdit.new()
	_new_id_edit.placeholder_text = "例如 tan_tiao_ning_jiao"
	_new_id_edit.custom_minimum_size = Vector2(220, 0)
	grid.add_child(_new_id_edit)

	var l2 := Label.new()
	l2.text = "中文显示名"
	grid.add_child(l2)
	_new_name_edit = LineEdit.new()
	_new_name_edit.placeholder_text = "例如 弹跳凝胶"
	grid.add_child(_new_name_edit)

	var l3 := Label.new()
	l3.text = "尺寸"
	grid.add_child(l3)
	_new_size_opt = OptionButton.new()
	_new_size_opt.add_item("Small (1×2)", 0)
	_new_size_opt.add_item("Medium (2×2)", 1)
	_new_size_opt.add_item("Large (3×2)", 2)
	grid.add_child(_new_size_opt)


func _reload_souls() -> void:
	_entries = IO_SCRIPT.scan_souls()
	_count_label.text = "%d" % _entries.size()
	if _selected_folder.is_empty() and not _entries.is_empty():
		_selected_folder = String(_entries[0]["folder"])
	_rebuild_list()
	_load_selected_into_tabs()


func _rebuild_list() -> void:
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()

	for entry in _entries:
		var soul := entry["soul"] as SoulData
		var folder := String(entry["folder"])
		var size_tag: StringName = IO_SCRIPT.get_size_tag(soul)
		if not _size_filter.is_empty() and size_tag != _size_filter:
			continue
		if not _search_text.is_empty():
			var hay := ("%s %s" % [soul.item_name, folder]).to_lower()
			if not hay.contains(_search_text):
				continue

		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.toggle_mode = true
		btn.button_pressed = folder == _selected_folder
		btn.focus_mode = Control.FOCUS_NONE
		var reg_mark := "" if bool(entry["registered"]) else " [未登记]"
		btn.text = "%s  [%s]%s" % [soul.item_name, SoulText.size_name(size_tag), reg_mark]
		btn.icon = soul.icon
		btn.expand_icon = true
		btn.custom_minimum_size = Vector2(0, 36)
		_apply_list_button_style(btn)
		btn.pressed.connect(func() -> void:
			_selected_folder = folder
			_rebuild_list()
			_load_selected_into_tabs()
		)
		_list_box.add_child(btn)


func _current_entry() -> Dictionary:
	for entry in _entries:
		if String(entry["folder"]) == _selected_folder:
			return entry
	return {}


func _load_selected_into_tabs() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	_emotion_shares.clear()
	_emotion_slider_ids.clear()
	_emotion_sliders_built = false
	TABS_SCRIPT.populate_basic_tab(_basic_box, entry, _refresh_preview)
	TABS_SCRIPT.populate_steps_tab(_steps_box, entry, _refresh_preview)
	TABS_SCRIPT.populate_triggers_tab(_triggers_box, entry, _refresh_preview)
	TABS_SCRIPT.populate_emotions_tab(_emotions_box, entry, _refresh_preview)
	TABS_SCRIPT.populate_tooltip_tab(_tooltip_box, entry, _refresh_preview)
	_refresh_preview()


func _refresh_preview() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var soul := entry["soul"] as SoulData
	_preview_icon.texture = soul.icon
	_sync_emotion_sliders(soul)
	var size_tag: StringName = IO_SCRIPT.get_size_tag(soul)
	var vals: Dictionary = METRICS_SCRIPT.simulate_values(soul, _emotion_shares)
	_preview_rich.text = METRICS_SCRIPT.build_tooltip_bbcode(soul, vals, _emotion_shares, size_tag)
	_metrics_label.text = (
		"占格: %dx%d (%d 格)\n当前冷却: %.2f 秒\n单次伤害: %.0f × %d\n总 DPS: %.1f  |  每格 DPS: %.2f\n使用范围: %s"
		% [
			soul.columns,
			soul.rows,
			int(vals["cells"]),
			float(vals["cooldown"]),
			float(vals["damage"]),
			int(vals["cast_times"]),
			float(vals["dps"]),
			float(vals["dps_per_cell"]),
			String(vals["use_ring_label"]),
		]
	)

	if _range_radar != null:
		_range_radar.call("set_ring_mask", int(vals["use_ring_mask"]))

	var errs: Array[String] = IO_SCRIPT.validate_soul(entry)
	if errs.is_empty():
		_validation_label.text = "✓ 校验通过（0 错误）"
		_validation_label.modulate = Color(0.45, 0.9, 0.55)
	else:
		_validation_label.text = "✗ 发现 %d 项问题：\n- %s" % [errs.size(), "\n- ".join(errs)]
		_validation_label.modulate = Color(0.95, 0.45, 0.45)


func _sync_emotion_sliders(soul: SoulData) -> void:
	var emo_ids: Array[StringName] = METRICS_SCRIPT.declared_emotion_ids(soul)
	if not _emotion_sliders_built or emo_ids != _emotion_slider_ids:
		if _emotion_slider_ids.is_empty() and _emotion_shares.is_empty():
			_emotion_shares = METRICS_SCRIPT.default_emotion_shares(emo_ids)
		else:
			_emotion_shares = METRICS_SCRIPT.sync_emotion_shares(_emotion_shares, emo_ids)
		_emotion_slider_ids = emo_ids
		_emotion_sliders_built = true
		_rebuild_emotion_sliders(emo_ids)

	var has_emotions := not emo_ids.is_empty()
	_emotion_even_btn.visible = has_emotions
	_emotion_zero_btn.visible = has_emotions
	if not has_emotions:
		_emotion_header_label.text = "情绪模拟（无情绪区间）"
		return

	var used: int = METRICS_SCRIPT.total_share(_emotion_shares, emo_ids)
	var free := maxi(METRICS_SCRIPT.MAX_EMOTION_TOTAL - used, 0)
	_emotion_header_label.text = "情绪模拟（已分配 %d%% · 剩余 %d%%）" % [used, free]

	_syncing_emotion_sliders = true
	for emo_id in emo_ids:
		var pct: int = METRICS_SCRIPT.share_of(_emotion_shares, emo_id)
		var slider := _emotion_sliders.get(emo_id) as HSlider
		if slider != null and not is_equal_approx(slider.value, float(pct)):
			slider.set_value_no_signal(float(pct))
		var val_lbl := _emotion_value_labels.get(emo_id) as Label
		if val_lbl != null:
			var sim_v: float = METRICS_SCRIPT.simulated_emotion_value(
				soul, emo_id, _emotion_shares
			)
			val_lbl.text = "%d%% (%s)" % [pct, TooltipText.format_number(sim_v)]
	_syncing_emotion_sliders = false


func _rebuild_emotion_sliders(emo_ids: Array[StringName]) -> void:
	for child in _emotion_sliders_box.get_children():
		_emotion_sliders_box.remove_child(child)
		child.queue_free()
	_emotion_sliders.clear()
	_emotion_value_labels.clear()

	if emo_ids.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "（当前魂灵未配置情绪区间）"
		empty_lbl.modulate = Color(0.65, 0.70, 0.78)
		_emotion_sliders_box.add_child(empty_lbl)
		return

	for emo_id in emo_ids:
		var item_box := VBoxContainer.new()
		item_box.add_theme_constant_override("separation", 2)
		_emotion_sliders_box.add_child(item_box)

		var row := HBoxContainer.new()
		item_box.add_child(row)

		var name_lbl := Label.new()
		name_lbl.text = SoulEmotion.display_name(emo_id)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)

		var val_lbl := Label.new()
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.modulate = Color(0.80, 0.88, 0.96)
		row.add_child(val_lbl)
		_emotion_value_labels[emo_id] = val_lbl

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = float(METRICS_SCRIPT.MAX_EMOTION_TOTAL)
		slider.step = 1.0
		slider.value = float(METRICS_SCRIPT.share_of(_emotion_shares, emo_id))
		slider.value_changed.connect(_on_emotion_slider_changed.bind(emo_id))
		item_box.add_child(slider)
		_emotion_sliders[emo_id] = slider


func _on_emotion_slider_changed(val: float, emo_id: StringName) -> void:
	if _syncing_emotion_sliders:
		return
	_emotion_shares = METRICS_SCRIPT.set_emotion_share(
		_emotion_shares, _emotion_slider_ids, emo_id, int(round(val))
	)
	_refresh_preview()


func _on_emotion_even_pressed() -> void:
	_emotion_shares = METRICS_SCRIPT.default_emotion_shares(_emotion_slider_ids)
	_refresh_preview()


func _on_emotion_zero_pressed() -> void:
	_emotion_shares.clear()
	for emo_id in _emotion_slider_ids:
		_emotion_shares[emo_id] = 0
	_refresh_preview()


func _open_create_dialog() -> void:
	_new_id_edit.text = ""
	_new_name_edit.text = ""
	_new_size_opt.select(0)
	_create_dialog.popup_centered()


func _on_create_confirmed() -> void:
	var size_tags: Array[StringName] = [&"Soul.tags.Small", &"Soul.tags.Medium", &"Soul.tags.Large"]
	var chosen_size := size_tags[clampi(_new_size_opt.selected, 0, 2)]
	var res: Dictionary = IO_SCRIPT.create_new_soul(_new_id_edit.text, _new_name_edit.text, chosen_size)
	if not bool(res.get("ok", false)):
		_status_label.text = "创建失败：%s" % String(res.get("error", ""))
		return
	IO_SCRIPT.sync_mod_json()
	_selected_folder = String(res["folder"])
	_reload_souls()
	_notify_editor_fs()
	_status_label.text = "已创建并同步 mod.json：%s" % String(res["path"])


func _on_save_current() -> void:
	var entry := _current_entry()
	var res: Dictionary = IO_SCRIPT.save_soul_entry(entry)
	if not bool(res.get("ok", false)):
		_status_label.text = "保存失败：%s" % String(res.get("error", ""))
		return
	_notify_editor_fs()
	_status_label.text = "已保存：%s" % String(entry.get("path", ""))
	_refresh_preview()


func _on_sync_mod_json() -> void:
	var res: Dictionary = IO_SCRIPT.sync_mod_json()
	if not bool(res.get("ok", false)):
		_status_label.text = "同步失败：%s" % String(res.get("error", ""))
		return
	_reload_souls()
	_status_label.text = "已按字母序同步 base_mods/core/mod.json（共 %d 颗魂灵）" % int(res.get("count", 0))


func _notify_editor_fs() -> void:
	if not Engine.is_editor_hint():
		return
	var editor_iface: Variant = Engine.get_singleton("EditorInterface")
	if editor_iface != null:
		var fs: Variant = editor_iface.call("get_resource_filesystem")
		if fs != null:
			fs.call("scan")


func _build_delete_dialog() -> void:
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = "确认删除魂灵"
	_delete_dialog.ok_button_text = "确认删除"
	_delete_dialog.confirmed.connect(_on_delete_confirmed)
	add_child(_delete_dialog)


func _open_delete_dialog() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		_status_label.text = "未选中可删除的魂灵"
		return
	var soul := entry["soul"] as SoulData
	var folder := String(entry["folder"])
	var refs: Array[String] = IO_SCRIPT.find_soul_references(folder)
	var msg := "即将永久删除魂灵「%s」（目录：%s/%s）并同步 base_mods/core/mod.json。" % [
		soul.item_name,
		IO_SCRIPT.SOULS_DIR,
		folder,
	]
	if not refs.is_empty():
		msg += "\n\n警告：以下怪物或地图掉落资源仍引用了此魂灵，删除后请同步清理：\n- %s" % "\n- ".join(refs)
	_delete_dialog.dialog_text = msg
	_delete_dialog.popup_centered()


func _on_delete_confirmed() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var folder := String(entry["folder"])
	var soul_name := (entry["soul"] as SoulData).item_name
	var res: Dictionary = IO_SCRIPT.delete_soul(folder)
	if not bool(res.get("ok", false)):
		_status_label.text = "删除失败：%s" % String(res.get("error", ""))
		return
	_selected_folder = ""
	_reload_souls()
	_notify_editor_fs()
	_status_label.text = "已删除魂灵「%s」并同步 mod.json（剩余 %d 颗）" % [soul_name, int(res.get("count", 0))]


func _apply_list_button_style(btn: Button) -> void:
	for color_key in ["icon_normal_color", "icon_pressed_color", "icon_hover_color", "icon_hover_pressed_color", "icon_focus_color"]:
		btn.add_theme_color_override(color_key, Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_pressed_color", Color.WHITE)

	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = Color(0.18, 0.20, 0.23, 0.90)
	normal_sb.set_corner_radius_all(4)
	normal_sb.set_content_margin_all(6)
	btn.add_theme_stylebox_override("normal", normal_sb)

	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = Color(0.24, 0.27, 0.32, 0.95)
	hover_sb.set_corner_radius_all(4)
	hover_sb.set_content_margin_all(6)
	btn.add_theme_stylebox_override("hover", hover_sb)

	var pressed_sb := StyleBoxFlat.new()
	pressed_sb.bg_color = Color(0.18, 0.34, 0.54, 1.0)
	pressed_sb.border_color = Color(0.42, 0.74, 1.0, 1.0)
	pressed_sb.set_border_width_all(1)
	pressed_sb.set_corner_radius_all(4)
	pressed_sb.set_content_margin_all(6)
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	btn.add_theme_stylebox_override("hover_pressed", pressed_sb)
