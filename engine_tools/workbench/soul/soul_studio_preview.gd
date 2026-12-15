@tool
class_name SoulStudioPreview
extends RefCounted


const IoScript = preload("res://engine_tools/workbench/soul/soul_studio_io.gd")
const MetricsScript = preload("res://engine_tools/workbench/soul/soul_studio_metrics.gd")
const RadarScript = preload("res://engine_tools/workbench/soul/soul_range_radar.gd")
const MUTED_COLOR := Color(0.65, 0.70, 0.78, 1.0)
const VALUE_COLOR := Color(0.80, 0.88, 0.96, 1.0)
const OK_COLOR := Color(0.45, 0.9, 0.55, 1.0)
const DRAFT_OK_COLOR := Color(0.55, 0.88, 1.0, 1.0)
const ERR_COLOR := Color(0.95, 0.45, 0.45, 1.0)

var editor: PanelContainer
var selected_entry: Callable
var preview_draft_mode: bool = false
var _emotion_shares: Dictionary = {}
var _rolled_emotion_shares: Dictionary = {}
var roll_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _emotion_slider_ids: Array[StringName] = []
var _emotion_sliders_built: bool = false
var _emotion_sliders: Dictionary = {}
var _emotion_value_labels: Dictionary = {}
var _syncing_emotion_sliders: bool = false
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


func build_right_preview(parent: Control) -> void:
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


func on_draft_changed() -> void:
	if _preview_rich == null:
		return
	_rolled_emotion_shares.clear()
	preview_draft_mode = true
	refresh_preview()


func _on_toggle_preview_mode() -> void:
	preview_draft_mode = not preview_draft_mode
	reset_emotions()
	refresh_preview()


func refresh_preview() -> void:
	if _preview_rich == null:
		return
	var soul: SoulData = null
	var entry: Dictionary = selected_entry.call()
	if preview_draft_mode and editor != null:
		soul = editor.call("build_preview_soul") as SoulData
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
	if preview_draft_mode and editor != null:
		var parse_errs: Array[String] = editor.call("get_parse_errors")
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


func reset_emotions() -> void:
	_emotion_shares.clear()
	_rolled_emotion_shares.clear()
	_emotion_slider_ids.clear()
	_emotion_sliders_built = false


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
	refresh_preview()


func _on_emotion_roll_pressed() -> void:
	var soul: SoulData = null
	if preview_draft_mode and editor != null:
		soul = editor.call("build_preview_soul") as SoulData
	else:
		var entry: Dictionary = selected_entry.call()
		if not entry.is_empty():
			soul = entry["soul"] as SoulData
	if soul == null or soul.emotion_ranges.is_empty():
		return
	var sim := soul.make_instance() as SoulData
	SoulEmotionRoller.roll(sim, SoulEmotion.DEFAULT_RARITY, roll_rng)
	_rolled_emotion_shares = sim.emotions.duplicate()
	for emo_id in _emotion_slider_ids:
		_emotion_shares[emo_id] = int(SoulEmotion.dict_get(_rolled_emotion_shares, emo_id, 0))
	refresh_preview()


func _on_emotion_even_pressed() -> void:
	_rolled_emotion_shares.clear()
	_emotion_shares = MetricsScript.default_emotion_shares(_emotion_slider_ids)
	refresh_preview()


func _on_emotion_zero_pressed() -> void:
	_rolled_emotion_shares.clear()
	_emotion_shares.clear()
	for emo_id in _emotion_slider_ids:
		_emotion_shares[emo_id] = 0
	refresh_preview()
