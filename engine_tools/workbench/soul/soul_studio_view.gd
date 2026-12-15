@tool
extends Control

const IoScript = preload("res://engine_tools/workbench/soul/soul_studio_io.gd")
const MetricsScript = preload("res://engine_tools/workbench/soul/soul_studio_metrics.gd")
const RadarScript = preload("res://engine_tools/workbench/soul/soul_range_radar.gd")
const DraftEditorScript = preload("res://engine_tools/workbench/soul/soul_tooltip_draft_editor.gd")

const BG_COLOR := Color(0.118, 0.137, 0.176, 1.0)
const SUB_COLOR := Color(0.7, 0.76, 0.86, 1.0)
const MUTED_COLOR := Color(0.65, 0.70, 0.78, 1.0)
const VALUE_COLOR := Color(0.80, 0.88, 0.96, 1.0)
const OK_COLOR := Color(0.45, 0.9, 0.55, 1.0)
const DRAFT_OK_COLOR := Color(0.55, 0.88, 1.0, 1.0)
const ERR_COLOR := Color(0.95, 0.45, 0.45, 1.0)
const BTN_BG_NORMAL := Color(0.18, 0.20, 0.23, 0.90)
const BTN_BG_HOVER := Color(0.24, 0.27, 0.32, 0.95)
const BTN_BG_PRESSED := Color(0.18, 0.34, 0.54, 1.0)
const BTN_BORDER_PRESSED := Color(0.42, 0.74, 1.0, 1.0)

var _entries: Array[Dictionary] = []
var _selected_folder: String = ""
var _size_filter: StringName = &""
var _search_text: String = ""
var _preview_draft_mode: bool = false
var _emotion_shares: Dictionary = {}
var _rolled_emotion_shares: Dictionary = {}
var _roll_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _emotion_slider_ids: Array[StringName] = []
var _emotion_sliders: Dictionary = {}
var _emotion_value_labels: Dictionary = {}
var _emotion_sliders_built: bool = false
var _syncing_emotion_sliders: bool = false

var _search_edit: LineEdit
var _size_all_btn: Button
var _list_box: VBoxContainer
var _count_label: Label
var _summary_label: RichTextLabel
var _code_view: CodeEdit
var _draft_editor: PanelContainer
var _preview_mode_label: Label
var _preview_mode_btn: Button
var _preview_icon: TextureRect
var _preview_rich: RichTextLabel
var _emotion_header_label: Label
var _emotion_roll_btn: Button
var _emotion_even_btn: Button
var _emotion_zero_btn: Button
var _emotion_sliders_box: VBoxContainer
var _metrics_label: Label
var _range_radar: Control
var _validation_label: Label
var _status_label: Label


func _ready() -> void:
	_roll_rng.randomize()
	_build_ui()
	_reload_souls()


func on_tab_shown() -> void:
	if _list_box != null:
		_reload_souls()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = BG_COLOR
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

	_build_center_inspector(right_split)
	_build_right_preview(right_split)
	_build_bottom_bar(root_v)


func _build_left_sidebar(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(240, 0)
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
	_count_label.modulate = SUB_COLOR
	head.add_child(_count_label)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "搜索魂灵名或 ID..."
	_search_edit.text_changed.connect(func(t: String) -> void:
		_search_text = t.strip_edges().to_lower()
		_rebuild_list()
	)
	v.add_child(_search_edit)

	_add_size_filters(v)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_box)


func _add_size_filters(v: VBoxContainer) -> void:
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
		if tag == &"":
			_size_all_btn = btn
		btn.pressed.connect(func() -> void:
			_size_filter = tag
			_rebuild_list()
		)
		filter_row.add_child(btn)


func _build_center_inspector(parent: Control) -> void:
	var center_split := HSplitContainer.new()
	center_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_split.custom_minimum_size = Vector2(640, 0)
	parent.add_child(center_split)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(280, 0)
	center_split.add_child(panel)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(pad)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	pad.add_child(v)

	var head := Label.new()
	head.text = "脚本定义与结构摘要（只读参考）"
	head.add_theme_font_size_override("font_size", 15)
	v.add_child(head)

	_summary_label = RichTextLabel.new()
	_summary_label.bbcode_enabled = true
	_summary_label.fit_content = true
	_summary_label.scroll_active = false
	_summary_label.selection_enabled = true
	_summary_label.add_theme_font_size_override("normal_font_size", 13)
	v.add_child(_summary_label)

	v.add_child(HSeparator.new())

	_code_view = CodeEdit.new()
	_code_view.editable = false
	_code_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_code_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_view.gutters_draw_line_numbers = true
	v.add_child(_code_view)

	_draft_editor = DraftEditorScript.new() as PanelContainer
	_draft_editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_draft_editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_draft_editor.custom_minimum_size = Vector2(350, 0)
	center_split.add_child(_draft_editor)
	_draft_editor.draft_changed.connect(_on_draft_changed)
	_draft_editor.load_selected_requested.connect(_on_load_selected_into_draft)
	_draft_editor.copy_requested.connect(_on_draft_copied)


func _build_right_preview(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(380, 0)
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

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 6)
	v.add_child(head_row)

	_preview_mode_label = Label.new()
	_preview_mode_label.text = "实时预览"
	_preview_mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_mode_label.add_theme_font_size_override("font_size", 16)
	head_row.add_child(_preview_mode_label)

	_preview_mode_btn = Button.new()
	_preview_mode_btn.text = "看当前草稿"
	_preview_mode_btn.focus_mode = Control.FOCUS_NONE
	_preview_mode_btn.pressed.connect(_on_toggle_preview_mode)
	head_row.add_child(_preview_mode_btn)

	_add_preview_card(v)

	_add_emotion_controls(v)

	v.add_child(HSeparator.new())
	var m_head := Label.new()
	m_head.text = "平衡性自检"
	m_head.add_theme_font_size_override("font_size", 15)
	v.add_child(m_head)

	_metrics_label = Label.new()
	_metrics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_metrics_label)

	_range_radar = RadarScript.new()
	v.add_child(_range_radar)

	_validation_label = Label.new()
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_validation_label)


func _add_preview_card(v: VBoxContainer) -> void:
	var card := PanelContainer.new()
	var tip_style := StyleBoxFlat.new()
	tip_style.bg_color = GameTheme.TOOLTIP_BG
	tip_style.border_color = GameTheme.TOOLTIP_BORDER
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


func _add_emotion_controls(v: VBoxContainer) -> void:
	var emo_head := HBoxContainer.new()
	emo_head.add_theme_constant_override("separation", 6)
	v.add_child(emo_head)

	_emotion_header_label = Label.new()
	_emotion_header_label.text = "情绪模拟"
	_emotion_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emo_head.add_child(_emotion_header_label)

	_emotion_roll_btn = Button.new()
	_emotion_roll_btn.text = "模拟掉落"
	_emotion_roll_btn.focus_mode = Control.FOCUS_NONE
	_emotion_roll_btn.pressed.connect(_on_emotion_roll_pressed)
	emo_head.add_child(_emotion_roll_btn)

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


func _build_bottom_bar(parent: Control) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	parent.add_child(bar)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.text = "左侧浏览魂灵库 · 中右编写 Tooltip 草稿并实时预览 · 点「复制给 AI」即可发给 AI 核对落地"
	bar.add_child(_status_label)

	var reload_btn := Button.new()
	reload_btn.text = "刷新魂灵库"
	reload_btn.pressed.connect(_reload_souls)
	bar.add_child(reload_btn)

	var sync_btn := Button.new()
	sync_btn.text = "同步 mod.json"
	sync_btn.pressed.connect(_on_sync_mod_json)
	bar.add_child(sync_btn)


func _reload_souls() -> void:
	_entries = IoScript.scan_souls()
	_count_label.text = "%d" % _entries.size()
	if _selected_folder.is_empty() and not _entries.is_empty():
		_selected_folder = String(_entries[0]["folder"])
	_rebuild_list()
	_load_selected()


func _rebuild_list() -> void:
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()

	for entry in _entries:
		var soul := entry["soul"] as SoulData
		var folder := String(entry["folder"])
		var size_tag: StringName = IoScript.get_size_tag(soul)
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
			_load_selected()
		)
		_list_box.add_child(btn)


func _current_entry() -> Dictionary:
	for entry in _entries:
		if String(entry["folder"]) == _selected_folder:
			return entry
	return {}


func _load_selected() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var soul := entry["soul"] as SoulData
	var path := String(entry.get("path", ""))
	_preview_draft_mode = false
	_emotion_shares.clear()
	_rolled_emotion_shares.clear()
	_emotion_slider_ids.clear()
	_emotion_sliders_built = false

	var hooks_text := PackedStringArray()
	for h in soul.event_hooks():
		if h is Dictionary:
			var hd := h as Dictionary
			hooks_text.append("%s (%s)" % [String(hd.get("name", "钩子")), ", ".join(PackedStringArray(hd.get("events", [])))])
	var cues_text := ", ".join(PackedStringArray(soul.declared_cues()))
	_summary_label.text = (
			"ID: [code]%s[/code]   路径: [code]%s[/code]\n"
			+ "基础属性: [code]%s[/code]\n"
			+ "类型: [code]%s[/code]   标签: [code]%s[/code]\n"
			+ "事件钩子: %s   声明 Cue: %s"
	) % [
		String(entry.get("id", "")),
		path,
		JSON.stringify(soul.base_attributes),
		", ".join(PackedStringArray(soul.types)),
		", ".join(PackedStringArray(soul.tags)),
		"；".join(hooks_text) if not hooks_text.is_empty() else "无",
		cues_text if not cues_text.is_empty() else "无",
	]
	_code_view.text = IoScript.read_source(path)
	_refresh_preview()


func _on_draft_changed() -> void:
	if _preview_rich == null:
		return
	_rolled_emotion_shares.clear()
	_preview_draft_mode = true
	_refresh_preview()


func _on_toggle_preview_mode() -> void:
	_preview_draft_mode = not _preview_draft_mode
	_emotion_shares.clear()
	_rolled_emotion_shares.clear()
	_emotion_slider_ids.clear()
	_emotion_sliders_built = false
	_refresh_preview()


func _on_load_selected_into_draft() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		if _status_label != null:
			_status_label.text = "当前没有选中的魂灵可载入"
		return
	var soul := entry["soul"] as SoulData
	_emotion_shares.clear()
	_rolled_emotion_shares.clear()
	_emotion_slider_ids.clear()
	_emotion_sliders_built = false
	_draft_editor.call("load_from_soul", soul)
	if _status_label != null:
		_status_label.text = "已将「%s」载入 Tooltip 草稿区" % soul.item_name


func _on_draft_copied(_text: String) -> void:
	if _status_label != null:
		_status_label.text = "已复制 Tooltip 草稿到剪贴板，直接粘贴发给 AI 即可"


func _refresh_preview() -> void:
	if _preview_rich == null:
		return
	var soul: SoulData = null
	var entry := _current_entry()
	if _preview_draft_mode and _draft_editor != null:
		soul = _draft_editor.call("build_preview_soul") as SoulData
		_preview_mode_label.text = "实时预览（草稿）"
		_preview_mode_btn.text = "看选中魂灵"
		_preview_mode_btn.disabled = entry.is_empty()
	else:
		if entry.is_empty():
			return
		soul = entry["soul"] as SoulData
		_preview_mode_label.text = "实时预览（魂灵库）"
		_preview_mode_btn.text = "看当前草稿"
		_preview_mode_btn.disabled = false

	if soul == null:
		return
	_preview_icon.texture = soul.icon
	_sync_emotion_sliders(soul)
	var is_rolled := not _rolled_emotion_shares.is_empty()
	var active_shares := _rolled_emotion_shares if is_rolled else _emotion_shares
	var size_tag: StringName = IoScript.get_size_tag(soul)
	var vals: Dictionary = MetricsScript.simulate_values(soul, active_shares)
	_preview_rich.text = MetricsScript.build_tooltip_bbcode(
			soul, vals, active_shares, size_tag, is_rolled
	)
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

	_refresh_validation(entry)


func _refresh_validation(entry: Dictionary) -> void:
	if _preview_draft_mode and _draft_editor != null:
		var parse_errs: Array[String] = _draft_editor.call("get_parse_errors")
		if parse_errs.is_empty():
			_validation_label.text = "✓ 草稿格式正常 · 点「复制给 AI」即可发给 AI 核对落地"
			_validation_label.modulate = DRAFT_OK_COLOR
		else:
			_validation_label.text = "✗ 草稿解析提示：\n- %s" % "\n- ".join(PackedStringArray(parse_errs))
			_validation_label.modulate = ERR_COLOR
	else:
		var errs: Array[String] = IoScript.validate_soul(entry)
		if errs.is_empty():
			_validation_label.text = "✓ 校验通过（0 错误）"
			_validation_label.modulate = OK_COLOR
		else:
			_validation_label.text = "✗ 发现 %d 项问题：\n- %s" % [errs.size(), "\n- ".join(errs)]
			_validation_label.modulate = ERR_COLOR


func _sync_emotion_sliders(soul: SoulData) -> void:
	var emo_ids: Array[StringName] = MetricsScript.declared_emotion_ids(soul)
	_ensure_emotion_sliders(emo_ids)

	var has_emotions := not emo_ids.is_empty()
	_emotion_roll_btn.visible = has_emotions
	_emotion_even_btn.visible = has_emotions
	_emotion_zero_btn.visible = has_emotions
	if not has_emotions:
		_emotion_header_label.text = "情绪模拟（无情绪区间）"
		return

	var is_rolled := not _rolled_emotion_shares.is_empty()
	var active_shares := _rolled_emotion_shares if is_rolled else _emotion_shares
	var used: int = MetricsScript.total_share(active_shares, emo_ids)
	var free := maxi(MetricsScript.MAX_EMOTION_TOTAL - used, 0)
	_emotion_header_label.text = (
			"情绪（模拟掉落）" if is_rolled else ("情绪（%d%% / 余%d%%）" % [used, free])
	)

	_syncing_emotion_sliders = true
	for emo_id in emo_ids:
		var pct: int = MetricsScript.share_of(active_shares, emo_id)
		var slider := _emotion_sliders.get(emo_id) as HSlider
		if slider != null and not is_equal_approx(slider.value, float(pct)):
			slider.set_value_no_signal(float(pct))
		var val_lbl := _emotion_value_labels.get(emo_id) as Label
		if val_lbl != null:
			var sim_v: float = MetricsScript.simulated_emotion_value(
					soul, emo_id, active_shares
			)
			val_lbl.text = "%d%% (%s)" % [pct, TooltipText.format_number(sim_v)]
	_syncing_emotion_sliders = false


func _ensure_emotion_sliders(emo_ids: Array[StringName]) -> void:
	if not _emotion_sliders_built or emo_ids != _emotion_slider_ids:
		if _emotion_slider_ids.is_empty() and _emotion_shares.is_empty():
			_emotion_shares = MetricsScript.default_emotion_shares(emo_ids)
		else:
			_emotion_shares = MetricsScript.sync_emotion_shares(_emotion_shares, emo_ids)
		_emotion_slider_ids = emo_ids
		_emotion_sliders_built = true
		_rebuild_emotion_sliders(emo_ids)


func _rebuild_emotion_sliders(emo_ids: Array[StringName]) -> void:
	for child in _emotion_sliders_box.get_children():
		_emotion_sliders_box.remove_child(child)
		child.queue_free()
	_emotion_sliders.clear()
	_emotion_value_labels.clear()

	if emo_ids.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "（当前魂灵未配置情绪区间）"
		empty_lbl.modulate = MUTED_COLOR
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
		val_lbl.modulate = VALUE_COLOR
		row.add_child(val_lbl)
		_emotion_value_labels[emo_id] = val_lbl

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = float(MetricsScript.MAX_EMOTION_TOTAL)
		slider.step = 1.0
		slider.value = float(MetricsScript.share_of(_emotion_shares, emo_id))
		slider.value_changed.connect(_on_emotion_slider_changed.bind(emo_id))
		item_box.add_child(slider)
		_emotion_sliders[emo_id] = slider


func _on_emotion_slider_changed(val: float, emo_id: StringName) -> void:
	if _syncing_emotion_sliders:
		return
	_rolled_emotion_shares.clear()
	_emotion_shares = MetricsScript.set_emotion_share(
			_emotion_shares, _emotion_slider_ids, emo_id, int(round(val))
	)
	_refresh_preview()


func _on_emotion_roll_pressed() -> void:
	var soul: SoulData = null
	if _preview_draft_mode and _draft_editor != null:
		soul = _draft_editor.call("build_preview_soul") as SoulData
	else:
		var entry := _current_entry()
		if not entry.is_empty():
			soul = entry["soul"] as SoulData
	if soul == null or soul.emotion_ranges.is_empty():
		return
	var sim := soul.make_instance() as SoulData
	SoulEmotionRoller.roll(sim, SoulEmotion.DEFAULT_RARITY, _roll_rng)
	_rolled_emotion_shares = sim.emotions.duplicate()
	for emo_id in _emotion_slider_ids:
		_emotion_shares[emo_id] = int(SoulEmotion.dict_get(_rolled_emotion_shares, emo_id, 0))
	_refresh_preview()


func _on_emotion_even_pressed() -> void:
	_rolled_emotion_shares.clear()
	_emotion_shares = MetricsScript.default_emotion_shares(_emotion_slider_ids)
	_refresh_preview()


func _on_emotion_zero_pressed() -> void:
	_rolled_emotion_shares.clear()
	_emotion_shares.clear()
	for emo_id in _emotion_slider_ids:
		_emotion_shares[emo_id] = 0
	_refresh_preview()


func _on_sync_mod_json() -> void:
	var res: Dictionary = IoScript.sync_mod_json()
	if not bool(res.get("ok", false)):
		_status_label.text = "同步失败：%s" % String(res.get("error", ""))
		return
	_reload_souls()
	_status_label.text = "已按字母序同步 base_mods/core/mod.json（共 %d 颗魂灵）" % int(res.get("count", 0))


func _apply_list_button_style(btn: Button) -> void:
	for color_key in ["icon_normal_color", "icon_pressed_color", "icon_hover_color", "icon_hover_pressed_color", "icon_focus_color"]:
		btn.add_theme_color_override(color_key, Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_pressed_color", Color.WHITE)

	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = BTN_BG_NORMAL
	normal_sb.set_corner_radius_all(4)
	normal_sb.set_content_margin_all(6)
	btn.add_theme_stylebox_override("normal", normal_sb)

	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = BTN_BG_HOVER
	hover_sb.set_corner_radius_all(4)
	hover_sb.set_content_margin_all(6)
	btn.add_theme_stylebox_override("hover", hover_sb)

	var pressed_sb := StyleBoxFlat.new()
	pressed_sb.bg_color = BTN_BG_PRESSED
	pressed_sb.border_color = BTN_BORDER_PRESSED
	pressed_sb.set_border_width_all(1)
	pressed_sb.set_corner_radius_all(4)
	pressed_sb.set_content_margin_all(6)
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	btn.add_theme_stylebox_override("hover_pressed", pressed_sb)


func get_palette_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in _entries:
		var soul := entry.get("soul") as SoulData
		var folder := String(entry.get("folder", ""))
		if soul == null or folder.is_empty():
			continue
		out.append({
			"folder": folder,
			"title": soul.item_name,
			"keywords": "soul 魂灵 %s %s" % [soul.item_name, folder],
		})
	return out


func select_soul_by_folder(folder_or_id: String) -> void:
	if folder_or_id.is_empty():
		return
	var matched := _find_entry_by_folder(folder_or_id)
	if matched.is_empty():
		return
	_selected_folder = String(matched.get("folder", ""))
	var soul := matched.get("soul") as SoulData
	var size_tag: StringName = IoScript.get_size_tag(soul)
	var hidden_by_size := not _size_filter.is_empty() and size_tag != _size_filter
	var hay := ("%s %s" % [soul.item_name if soul != null else "", _selected_folder]).to_lower()
	var hidden_by_search := not _search_text.is_empty() and not hay.contains(_search_text)
	if hidden_by_size or hidden_by_search:
		_size_filter = &""
		_search_text = ""
		if _search_edit != null:
			_search_edit.text = ""
		if _size_all_btn != null:
			_size_all_btn.set_pressed_no_signal(true)
	_rebuild_list()
	_load_selected()


func _find_entry_by_folder(folder_or_id: String) -> Dictionary:
	var trimmed := folder_or_id.trim_suffix("_soul")
	var matched: Dictionary = {}
	for entry in _entries:
		var folder := String(entry.get("folder", ""))
		var id_str := String(entry.get("id", ""))
		if folder == folder_or_id or id_str == folder_or_id or folder == trimmed:
			matched = entry
			break
	return matched
