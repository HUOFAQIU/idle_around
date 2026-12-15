@tool
extends PanelContainer

signal draft_changed()
signal copy_requested(text: String)
signal load_selected_requested()

const PANEL_BG := Color(0.105, 0.125, 0.165, 1.0)
const PANEL_BORDER := Color(0.28, 0.34, 0.44, 1.0)
const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.68, 0.76, 0.86, 1.0)
const HINT_COLOR := Color(0.58, 0.72, 0.84, 1.0)
const RING_ON_COLOR := Color(0.42, 0.86, 1.0, 1.0)
const RING_OFF_COLOR := Color(0.72, 0.76, 0.84, 1.0)
const CHIP_OFF_BG := Color(0.16, 0.19, 0.24, 1.0)
const CHIP_ON_BG := Color(0.16, 0.23, 0.31, 1.0)
const CHIP_OFF_TEXT := Color(0.72, 0.76, 0.84, 1.0)
const CHIP_DISABLED_TEXT := Color(0.42, 0.46, 0.52, 1.0)
const ROW_BG := Color(0.14, 0.17, 0.22, 0.92)
const ROW_BORDER := Color(0.24, 0.30, 0.38, 1.0)

const RING_SHORT_NAMES: Array[String] = [
	"近1", "近2", "近3",
	"中1", "中2", "中3",
	"远1", "远2", "远3",
]

const SIZE_LABELS: Array[String] = ["小型", "中型", "大型"]

var _size_index: int = 0
var _use_rings: int = 0
var _seeded_base_attrs: Dictionary = {}
var _emotion_ranges: Dictionary = {}
var _source_soul: SoulData = null
var _source_size_index: int = -1
var _syncing: bool = false

var _name_edit: LineEdit
var _size_buttons: Array[Button] = []
var _crit_spin: SpinBox
var _types_edit: LineEdit
var _ring_buttons: Array[Button] = []
var _ring_summary_label: Label
var _body_edit: TextEdit
var _emotion_header_label: Label
var _emotion_chips: Dictionary = {}
var _emotion_rows_box: VBoxContainer
var _notes_edit: TextEdit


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


static func _resolve_type_tag(token: String) -> StringName:
	for key in SoulText.TYPE_NAMES:
		if String(SoulText.TYPE_NAMES[key]) == token:
			return key as StringName
	if token.begins_with("Soul.types."):
		return StringName(token)
	return StringName("Soul.types." + token)


static func _extract_cooldown_from_body(body: String) -> float:
	var rx := RegEx.new()
	rx.compile("\\(\\s*([0-9]+(?:\\.[0-9]+)?)\\s*秒\\s*\\)")
	var m := rx.search(body)
	return float(m.get_string(1)) if m != null else 0.0


static func _flatten_static_vars(text: String, soul: SoulData) -> String:
	if soul == null or text.is_empty():
		return text
	var preview := SoulPreview.base_for(soul)
	var vars: Dictionary = soul.tooltip_vars(preview)
	var out := text
	for raw_k in vars:
		var key_str := String(raw_k)
		var key_sn := StringName(key_str)
		if (
				SoulEmotion.is_valid(key_sn)
				or SoulAttrKeys.is_known(key_sn)
				or SoulData.PLACEHOLDER_ALIASES.has(key_str)
		):
			continue
		var token := "{%s}" % key_str
		if not out.contains(token):
			continue
		var val: Variant = vars[raw_k]
		var formatted := (
				TooltipText.format_number(float(val))
				if (val is int or val is float)
				else String(val)
		)
		out = out.replace(token, formatted)
	return out


func _ready() -> void:
	_build_ui()
	reset_to_new_draft()


func reset_to_new_draft() -> void:
	_syncing = true
	_name_edit.text = "新魂灵"
	_size_index = 0
	_crit_spin.value = 0.0
	_types_edit.text = ""
	_use_rings = 0
	_seeded_base_attrs.clear()
	_emotion_ranges.clear()
	_source_soul = null
	_source_size_index = -1
	_body_edit.text = "( 4 秒 )\n> 对血量百分比最低的怪物造成 20 点伤害"
	_notes_edit.text = ""
	_sync_size_buttons()
	_sync_ring_buttons()
	_sync_emotion_chips()
	_rebuild_emotion_rows()
	_syncing = false
	draft_changed.emit()


func load_from_soul(soul: SoulData) -> void:
	if soul == null:
		return
	_syncing = true
	_source_soul = soul
	_name_edit.text = soul.item_name
	var st := soul.size_tag()
	_size_index = 2 if st == &"Soul.tags.Large" else (1 if st == &"Soul.tags.Medium" else 0)
	_source_size_index = _size_index
	_seeded_base_attrs = soul.base_attributes.duplicate()
	_crit_spin.value = float(
			soul.base_attributes.get(
					SoulAttrKeys.CRIT_CHANCE,
					soul.base_attributes.get(String(SoulAttrKeys.CRIT_CHANCE), 0.0)
		)
	)
	var type_labels := PackedStringArray()
	for t in soul.types:
		type_labels.append(SoulText.type_name(t))
	_types_edit.text = ", ".join(type_labels)
	_use_rings = soul.use_ring_mask()
	var body_text := "\n---\n".join(soul.tooltip_blocks)
	_body_edit.text = _flatten_static_vars(body_text, soul)

	_emotion_ranges.clear()
	for emo_id in SoulEmotion.ordered_ids(soul.emotion_ranges):
		var bounds: Variant = SoulEmotion.dict_get(soul.emotion_ranges, emo_id, null)
		if bounds is Vector2:
			_emotion_ranges[emo_id] = bounds as Vector2
	_notes_edit.text = ""
	_sync_size_buttons()
	_sync_ring_buttons()
	_sync_emotion_chips()
	_rebuild_emotion_rows()
	_syncing = false
	draft_changed.emit()


func parse_emotion_ranges() -> Dictionary:
	return {"ranges": _emotion_ranges.duplicate(), "errors": []}


func get_parse_errors() -> Array[String]:
	if _emotion_ranges.size() > SoulEmotion.MAX_TYPES:
		return ["情绪区间超出上限（当前 %d 个，最多 %d 个）" % [_emotion_ranges.size(), SoulEmotion.MAX_TYPES]]
	return []


func build_preview_soul() -> SoulData:
	var soul: SoulData = (
			(_source_soul.make_instance() as SoulData) if _source_soul != null else SoulData.new()
	)
	var clean_name := _name_edit.text.strip_edges()
	soul.item_name = clean_name if not clean_name.is_empty() else "未命名魂灵"
	soul.set_size(_selected_size_enum())
	if _source_soul != null and _size_index == _source_size_index and _source_soul.icon != null:
		soul.icon = _source_soul.icon
	else:
		var icon_path := String(
				SoulData.SIZE_TO_ICON.get(soul.size_tag(), SoulData.SIZE_TO_ICON[&"Soul.tags.Small"])
		)
		if ResourceLoader.exists(icon_path):
			soul.icon = ResourceLoader.load(icon_path) as Texture2D
	soul.use_rings = _use_rings
	soul.set_tooltip(_body_edit.text)

	var type_list := _read_type_tags()
	soul.set_types(type_list)
	soul.emotion_ranges = _emotion_ranges.duplicate()

	_apply_base_attributes(soul)
	return soul


func _apply_base_attributes(soul: SoulData) -> void:
	var base := _seeded_base_attrs.duplicate()
	if _crit_spin.value > 0.0:
		base[SoulAttrKeys.CRIT_CHANCE] = _crit_spin.value
	else:
		base.erase(SoulAttrKeys.CRIT_CHANCE)
	if not base.has(SoulAttrKeys.COOLDOWN_MAX) and not base.has(String(SoulAttrKeys.COOLDOWN_MAX)):
		var cd := _extract_cooldown_from_body(_body_edit.text)
		if cd > 0.0:
			base[SoulAttrKeys.COOLDOWN_MAX] = cd
	soul.base_attributes = base


func _read_type_tags() -> Array[StringName]:
	var type_list: Array[StringName] = []
	var raw_types := _types_edit.text.replace("，", ",").replace("、", ",").replace("/", ",")
	for raw_tok in raw_types.split(",", false):
		var tok := raw_tok.strip_edges()
		if tok.is_empty():
			continue
		var mapped := _resolve_type_tag(tok)
		if not type_list.has(mapped):
			type_list.append(mapped)
	return type_list


func build_ai_handoff_text() -> String:
	var lines := PackedStringArray()
	lines.append("【魂灵 Tooltip 草稿】")
	var clean_name := _name_edit.text.strip_edges()
	lines.append("名称：%s" % (clean_name if not clean_name.is_empty() else "未命名"))
	var size_text := "%s (%dx2)" % [SIZE_LABELS[_size_index], _size_index + 1]
	lines.append("尺寸：%s" % size_text)
	var clean_types := _types_edit.text.strip_edges()
	if not clean_types.is_empty():
		lines.append("类型：%s" % clean_types)
	lines.append("使用范围：%s" % NineRings.format_mask(_use_rings))
	if _crit_spin.value > 0.0:
		lines.append("暴击率：%s%%" % TooltipText.format_number(_crit_spin.value))
	var clean_emo := _format_emotion_ranges_line()
	if not clean_emo.is_empty():
		lines.append("情绪区间：%s" % clean_emo)
	lines.append("")
	lines.append("--- Tooltip 正文 ---")
	lines.append(_body_edit.text.strip_edges())
	var clean_notes := _notes_edit.text.strip_edges()
	if not clean_notes.is_empty():
		lines.append("")
		lines.append("--- 补充备注 ---")
		lines.append(clean_notes)
	return "\n".join(lines)


func _build_ui() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	add_child(v)

	_build_toolbar(v)
	_build_header_fields(v)
	_build_ring_selector(v)

	var body_emo_split := VSplitContainer.new()
	body_emo_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_emo_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body_emo_split)

	var top_box := VBoxContainer.new()
	top_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_box.size_flags_stretch_ratio = 1.65
	top_box.custom_minimum_size = Vector2(0, 180)
	top_box.add_theme_constant_override("separation", 4)
	body_emo_split.add_child(top_box)
	_build_body_editor(top_box)

	var bottom_box := VBoxContainer.new()
	bottom_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_box.size_flags_stretch_ratio = 1.0
	bottom_box.custom_minimum_size = Vector2(0, 180)
	bottom_box.add_theme_constant_override("separation", 6)
	body_emo_split.add_child(bottom_box)
	_build_emotion_editor(bottom_box)

	_build_notes_field(v)


func _build_toolbar(parent: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	parent.add_child(bar)

	var title := Label.new()
	title.text = "Tooltip 草稿编写"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	bar.add_child(title)

	var new_btn := Button.new()
	new_btn.text = "新建草稿"
	new_btn.focus_mode = Control.FOCUS_NONE
	new_btn.pressed.connect(reset_to_new_draft)
	bar.add_child(new_btn)

	var load_btn := Button.new()
	load_btn.text = "载入当前魂灵"
	load_btn.focus_mode = Control.FOCUS_NONE
	load_btn.pressed.connect(func() -> void: load_selected_requested.emit())
	bar.add_child(load_btn)

	var copy_btn := Button.new()
	copy_btn.text = "复制给 AI"
	copy_btn.focus_mode = Control.FOCUS_NONE
	copy_btn.pressed.connect(_on_copy_pressed)
	bar.add_child(copy_btn)


func _build_header_fields(parent: VBoxContainer) -> void:
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	parent.add_child(row1)

	var name_lbl := Label.new()
	name_lbl.text = "名称"
	row1.add_child(name_lbl)

	_name_edit = LineEdit.new()
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.placeholder_text = "中文名称（如：寒霜狼）"
	_name_edit.text_changed.connect(func(_t: String) -> void: _emit_draft_changed())
	row1.add_child(_name_edit)

	var size_group := ButtonGroup.new()
	size_group.allow_unpress = false
	_size_buttons.clear()
	for i in SIZE_LABELS.size():
		var btn := Button.new()
		btn.text = SIZE_LABELS[i]
		btn.toggle_mode = true
		btn.button_group = size_group
		btn.focus_mode = Control.FOCUS_NONE
		var idx := i
		btn.pressed.connect(func() -> void:
			_size_index = idx
			_emit_draft_changed()
		)
		row1.add_child(btn)
		_size_buttons.append(btn)

	var crit_lbl := Label.new()
	crit_lbl.text = "暴击"
	row1.add_child(crit_lbl)

	_crit_spin = SpinBox.new()
	_crit_spin.min_value = 0.0
	_crit_spin.max_value = 100.0
	_crit_spin.step = 1.0
	_crit_spin.suffix = "%"
	_crit_spin.custom_minimum_size = Vector2(76, 0)
	_crit_spin.value_changed.connect(func(_v: float) -> void: _emit_draft_changed())
	row1.add_child(_crit_spin)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	parent.add_child(row2)

	var type_lbl := Label.new()
	type_lbl.text = "类型"
	row2.add_child(type_lbl)

	_types_edit = LineEdit.new()
	_types_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_types_edit.placeholder_text = "例如：狼, 动物（逗号分隔，留空则无类型）"
	_types_edit.text_changed.connect(func(_t: String) -> void: _emit_draft_changed())
	row2.add_child(_types_edit)


func _build_ring_selector(parent: VBoxContainer) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	parent.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	box.add_child(top)

	var lbl := Label.new()
	lbl.text = "使用范围"
	top.add_child(lbl)

	_ring_summary_label = Label.new()
	_ring_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ring_summary_label.add_theme_color_override("font_color", SUB_COLOR)
	top.add_child(_ring_summary_label)

	for spec in [
			{"label": "无限", "mask": 0},
			{"label": "近", "mask": NineRings.NEAR_RINGS_MASK},
			{"label": "近+中", "mask": NineRings.NEAR_RINGS_MASK | NineRings.MID_RINGS_MASK},
			{"label": "中", "mask": NineRings.MID_RINGS_MASK},
			{"label": "远", "mask": NineRings.FAR_RINGS_MASK},
	]:
		var btn := Button.new()
		btn.text = String(spec["label"])
		btn.focus_mode = Control.FOCUS_NONE
		var mask_val := int(spec["mask"])
		btn.pressed.connect(func() -> void:
			_use_rings = mask_val
			_sync_ring_buttons()
			_emit_draft_changed()
		)
		top.add_child(btn)

	var ring_row := HBoxContainer.new()
	ring_row.add_theme_constant_override("separation", 3)
	box.add_child(ring_row)

	_ring_buttons.clear()
	for i in range(NineRings.RING_COUNT):
		var btn := Button.new()
		btn.text = RING_SHORT_NAMES[i]
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bit := 1 << i
		btn.toggled.connect(func(pressed: bool) -> void:
			if _syncing:
				return
			if pressed:
				_use_rings |= bit
			else:
				_use_rings &= ~bit
			_sync_ring_buttons()
			_emit_draft_changed()
		)
		ring_row.add_child(btn)
		_ring_buttons.append(btn)


func _build_body_editor(parent: VBoxContainer) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	parent.add_child(bar)

	var lbl := Label.new()
	lbl.text = "Tooltip 正文"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(lbl)

	for spec in [
			{"label": "+ 冷却行", "snippet": "( 4 秒 )"},
			{"label": "+ 主动行", "snippet": "> "},
			{"label": "+ 被动行", "snippet": "- "},
			{"label": "+ 分隔", "snippet": "---"},
	]:
		var btn := Button.new()
		btn.text = String(spec["label"])
		btn.focus_mode = Control.FOCUS_NONE
		var snippet := String(spec["snippet"])
		btn.pressed.connect(func() -> void: _insert_snippet(snippet))
		bar.add_child(btn)

	var hint := Label.new()
	hint.text = "关键词自动着色：伤害 灼烧 剧毒 护盾 治疗 生命再生 加速 减速 冻结 迅捷 迟缓 充能 暴击"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", HINT_COLOR)
	parent.add_child(hint)

	_body_edit = TextEdit.new()
	_body_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_edit.custom_minimum_size = Vector2(0, 90)
	_body_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_body_edit.placeholder_text = "直接按游戏 Tooltip 格式书写，支持 {damage} 等占位符，多段用单独一行 --- 分隔"
	_body_edit.text_changed.connect(_emit_draft_changed)
	parent.add_child(_body_edit)


func _build_emotion_editor(parent: VBoxContainer) -> void:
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


func _build_notes_field(parent: VBoxContainer) -> void:
	var note_lbl := Label.new()
	note_lbl.text = "给 AI 的补充备注（选填）"
	note_lbl.add_theme_font_size_override("font_size", 12)
	note_lbl.add_theme_color_override("font_color", SUB_COLOR)
	parent.add_child(note_lbl)

	_notes_edit = TextEdit.new()
	_notes_edit.custom_minimum_size = Vector2(0, 56)
	_notes_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_notes_edit.placeholder_text = "可选：写 Tooltip 未写明的规则或特效想法（例：投射物冰箭、叠层上限 5、仅主动触发）"
	parent.add_child(_notes_edit)


func _insert_snippet(snippet: String) -> void:
	var line := _body_edit.get_caret_line()
	var cur_line := _body_edit.get_line(line)
	var prefix := ""
	if not cur_line.is_empty():
		_body_edit.set_caret_column(cur_line.length())
		prefix = "\n"
	_body_edit.insert_text_at_caret(prefix + snippet)
	_body_edit.grab_focus()
	_emit_draft_changed()


func _on_copy_pressed() -> void:
	var text := build_ai_handoff_text()
	DisplayServer.clipboard_set(text)
	copy_requested.emit(text)


func _emit_draft_changed() -> void:
	if not _syncing:
		draft_changed.emit()


func _sync_size_buttons() -> void:
	for i in _size_buttons.size():
		_size_buttons[i].set_pressed_no_signal(i == _size_index)


func _sync_ring_buttons() -> void:
	var was_syncing := _syncing
	_syncing = true
	for i in _ring_buttons.size():
		var active := (_use_rings & (1 << i)) != 0
		var btn := _ring_buttons[i]
		btn.set_pressed_no_signal(active)
		btn.modulate = RING_ON_COLOR if active else RING_OFF_COLOR
	_ring_summary_label.text = NineRings.format_mask(_use_rings)
	_syncing = was_syncing


func _selected_size_enum() -> SoulData.Size:
	match _size_index:
		1:
			return SoulData.Size.MEDIUM
		2:
			return SoulData.Size.LARGE
		_:
			return SoulData.Size.SMALL


func _insert_inline_token(token: String) -> void:
	_body_edit.insert_text_at_caret(token)
	_body_edit.grab_focus()
	_emit_draft_changed()


func _on_emotion_chip_toggled(pressed: bool, emo_id: StringName) -> void:
	if _syncing:
		return
	if pressed:
		if not _emotion_ranges.has(emo_id):
			if _emotion_ranges.size() >= SoulEmotion.MAX_TYPES:
				_sync_emotion_chips()
				return
			_emotion_ranges[emo_id] = _default_emotion_bounds(emo_id)
	else:
		_emotion_ranges.erase(emo_id)
	_sync_emotion_chips()
	_rebuild_emotion_rows()
	_emit_draft_changed()


func _on_extract_emotions_pressed() -> void:
	var rx := RegEx.new()
	rx.compile("\\{([a-zA-Z0-9_]+)\\}")
	var added := false
	for m in rx.search_all(_body_edit.text):
		if _emotion_ranges.size() >= SoulEmotion.MAX_TYPES:
			break
		var emo_id := StringName(m.get_string(1))
		if SoulEmotion.is_valid(emo_id) and not _emotion_ranges.has(emo_id):
			_emotion_ranges[emo_id] = _default_emotion_bounds(emo_id)
			added = true
	if added:
		_sync_emotion_chips()
		_rebuild_emotion_rows()
		_emit_draft_changed()


func _on_clear_emotions_pressed() -> void:
	if _emotion_ranges.is_empty():
		return
	_emotion_ranges.clear()
	_sync_emotion_chips()
	_rebuild_emotion_rows()
	_emit_draft_changed()


func _sync_emotion_chips() -> void:
	var was_syncing := _syncing
	_syncing = true
	var count := _emotion_ranges.size()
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
		var active := _emotion_ranges.has(emo_id)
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


func _rebuild_emotion_rows() -> void:
	if _emotion_rows_box == null:
		return
	for child in _emotion_rows_box.get_children():
		_emotion_rows_box.remove_child(child)
		child.queue_free()

	if _emotion_ranges.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "点击上方标签启用情绪区间，或点「从正文提取」自动识别正文中的 {cooldown} / {damage} 等占位符"
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", HINT_COLOR)
		_emotion_rows_box.add_child(empty_lbl)
		return

	for emo_id in SoulEmotion.ordered_ids(_emotion_ranges):
		var bounds_var: Variant = _emotion_ranges.get(emo_id, null)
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
		var cur := _emotion_ranges.get(emo_id, span) as Vector2
		_emotion_ranges[emo_id] = Vector2(v, cur.y)
		_emit_draft_changed()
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
		var cur := _emotion_ranges.get(emo_id, span) as Vector2
		_emotion_ranges[emo_id] = Vector2(cur.x, v)
		_emit_draft_changed()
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
	insert_btn.pressed.connect(func() -> void: _insert_inline_token(token))
	row.add_child(insert_btn)

	var remove_btn := Button.new()
	remove_btn.text = "×"
	remove_btn.focus_mode = Control.FOCUS_NONE
	remove_btn.custom_minimum_size = Vector2(26, 0)
	remove_btn.pressed.connect(func() -> void:
		_emotion_ranges.erase(emo_id)
		_sync_emotion_chips()
		_rebuild_emotion_rows()
		_emit_draft_changed()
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


func _format_emotion_ranges_line() -> String:
	var parts := PackedStringArray()
	for emo_id in SoulEmotion.ordered_ids(_emotion_ranges):
		var bounds_var: Variant = _emotion_ranges.get(emo_id, null)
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
