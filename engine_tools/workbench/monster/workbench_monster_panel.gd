class_name WorkbenchMonsterPanel
extends Control

signal status_changed(msg: String, is_warn: bool)
signal action_toast_requested(
		msg: String,
		kind: String,
		action_label: String,
		action_cb: Callable,
		duration: float
)
signal dirty_changed(is_dirty: bool)
signal trial_stop_requested
signal open_soul_requested(soul_id: String)
signal open_vessel_requested(vessel_id: String)
signal subject_changed(label: String)

const ThemeLib := preload("res://engine_tools/workbench/ui/workbench_theme.gd")
const SectionScript := preload("res://engine_tools/workbench/ui/workbench_section.gd")
const UndoStackScript := preload("res://engine_tools/workbench/ui/workbench_undo_stack.gd")

const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)
const OK_COLOR := Color(0.45, 0.92, 0.58, 1.0)
const WARN_COLOR := Color(1.0, 0.78, 0.35, 1.0)
const FRIEND_COLOR := Color(0.45, 0.90, 1.0, 1.0)

const UNIT_KIND_LABELS: Array[String] = ["Enemy (敌方)", "Friend (伙伴)", "Both (通用)"]
const TIER_LABELS: Array[String] = ["Mob (小怪)", "Elite (精英)", "Boss (首领)"]
const MOVE_STYLE_LABELS: Array[String] = ["Chase (直追)", "Orbit (绕圈)", "Hold Ring (保持交战环)"]
const ENGAGE_RING_LABELS: Array[String] = [
	"自动推导（按魂灵最高环）",
	"1 · 近一",
	"2 · 近二",
	"3 · 近三",
	"4 · 中一",
	"5 · 中二",
	"6 · 中三",
	"7 · 远一",
	"8 · 远二",
	"9 · 远三",
]
const ATTACK_AI_LABELS: Array[String] = [
	"Nearest (最近目标)",
	"Lowest HP (优先残血)",
	"Highest Tier (优先高阶)",
	"Guard Player (护卫主角)",
	"Support Player (辅助主角)",
]

const StudioData := preload("res://engine_tools/workbench/monster/workbench_monster_data.gd")
const StudioStage := preload("res://engine_tools/workbench/workbench_stage.gd")

var _data: StudioData
var _stage: StudioStage
var _characters: Array[CharacterDefinition] = []
var _subject_entries: Array[Dictionary] = []
var _current_idx: int = -1
var _dirty: bool = false
var _syncing_ui: bool = false
var _undo_stack := UndoStackScript.new()
var _soul_section: WorkbenchSection
var _anim_section: WorkbenchSection
var _left_panel: PanelContainer
var _right_panel: PanelContainer

var _subject_opt: OptionButton
var _save_btn: Button
var _audit_label: Label
var _phase_label: Label

var _monster_only_box: VBoxContainer
var _player_info_lbl: Label
var _player_vessel_section: VBoxContainer
var _player_vessel_opt: OptionButton
var _attached_vessel_scale_row: HBoxContainer
var _attached_vessel_scale_slider: HSlider
var _attached_vessel_scale_val: Label
var _icon_rect: TextureRect
var _name_edit: LineEdit
var _kind_opt: OptionButton
var _tier_opt: OptionButton
var _hp_spin: SpinBox
var _speed_spin: SpinBox
var _radius_spin: SpinBox
var _move_opt: OptionButton
var _engage_ring_opt: OptionButton
var _ai_opt: OptionButton

var _soul_add_opt: OptionButton
var _soul_list_box: VBoxContainer

var _scale_slider: HSlider
var _scale_val: Label
var _hit_slider: HSlider
var _hit_val: Label
var _top_height_lbl: Label
var _debris_picker: ColorPickerButton
var _manual_u_slider: HSlider
var _manual_u_val: Label

var _hop_check: CheckBox
var _flash_picker: ColorPickerButton
var _curve_status_lbl: Label
var _anim_sliders: Dictionary = {}
var _anim_val_labels: Dictionary = {}

var _create_dialog: PanelContainer
var _new_id_edit: LineEdit
var _new_name_edit: LineEdit
var _new_kind_opt: OptionButton
var _new_tier_opt: OptionButton
var _new_err_label: Label


func setup(data: StudioData, stage: StudioStage) -> void:
	_data = data
	_stage = stage
	_characters = CharacterCatalog.all()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_left_panel()
	_build_right_panel()
	_build_create_dialog()
	reload_subjects(0)


func reload_subjects(prefer_idx: int = -1) -> void:
	var keep_idx := _current_idx if prefer_idx < 0 else prefer_idx
	_subject_entries.clear()
	for i in range(_data.monsters.size()):
		var entry := _data.monsters[i]
		_subject_entries.append({
			"kind": "monster",
			"monster_idx": i,
			"entry": entry,
		})
	for ch in _characters:
		if ch != null and ch.profile != null:
			_subject_entries.append({
				"kind": "player",
				"char_def": ch,
			})
	_populate_dropdowns()
	if not _subject_entries.is_empty():
		select_subject(clampi(keep_idx, 0, _subject_entries.size() - 1))


func select_monster_by_index(monster_idx: int) -> void:
	for i in range(_subject_entries.size()):
		var s := _subject_entries[i]
		if String(s.get("kind", "")) == "monster" and int(s.get("monster_idx", -1)) == monster_idx:
			select_subject(i)
			return


func current_monster() -> MonsterData:
	if _current_idx < 0 or _current_idx >= _subject_entries.size():
		return null
	var s := _subject_entries[_current_idx]
	if String(s.get("kind", "")) != "monster":
		return null
	var entry: Dictionary = s.get("entry", {})
	return entry.get("resource") as MonsterData


func step_ui() -> void:
	if visible and _phase_label != null and _stage != null:
		_phase_label.text = _stage.current_attack_phase_label()


func save_current() -> void:
	_on_save_pressed()


func set_side_panels_visible(on: bool) -> void:
	if _left_panel != null:
		_left_panel.visible = on
	if _right_panel != null:
		_right_panel.visible = on


func _current_subject() -> Dictionary:
	if _current_idx < 0 or _current_idx >= _subject_entries.size():
		return {}
	return _subject_entries[_current_idx]


func _current_player_def() -> CharacterDefinition:
	var s := _current_subject()
	if String(s.get("kind", "")) != "player":
		return null
	return s.get("char_def") as CharacterDefinition


func _make_panel_style() -> StyleBoxFlat:
	return ThemeLib.make_panel_style(0.88, 6, 10, 8)


func _add_section_title(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", TITLE_COLOR)
	parent.add_child(lbl)


func _build_left_panel() -> void:
	_left_panel = PanelContainer.new()
	_left_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_left_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left_panel.offset_left = 10
	_left_panel.offset_right = 336
	_left_panel.offset_top = 98
	_left_panel.offset_bottom = -12
	add_child(_left_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	_add_section_title(vbox, "标定对象（怪物 / 伙伴 / 主角）")

	_subject_opt = OptionButton.new()
	_subject_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subject_opt.item_selected.connect(select_subject)
	vbox.add_child(_subject_opt)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	vbox.add_child(act_row)

	var new_btn := Button.new()
	new_btn.text = "+ 新建怪物"
	new_btn.pressed.connect(_open_create_dialog)
	act_row.add_child(new_btn)

	_save_btn = Button.new()
	_save_btn.text = "保存 .tres"
	_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_btn.pressed.connect(_on_save_pressed)
	act_row.add_child(_save_btn)

	_audit_label = Label.new()
	_audit_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_audit_label.text = "✓ 校验通过"
	act_row.add_child(_audit_label)

	_player_info_lbl = Label.new()
	_player_info_lbl.visible = false
	_player_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_player_info_lbl.add_theme_color_override("font_color", FRIEND_COLOR)
	vbox.add_child(_player_info_lbl)

	_build_player_vessel_section(vbox)

	_build_monster_header(vbox)

	_add_monster_stats()
	_add_monster_behavior()

	_build_soul_section()


func _build_player_vessel_section(vbox: VBoxContainer) -> void:
	_player_vessel_section = VBoxContainer.new()
	_player_vessel_section.visible = false
	_player_vessel_section.add_theme_constant_override("separation", 6)
	vbox.add_child(_player_vessel_section)

	var pv_row := HBoxContainer.new()
	pv_row.add_theme_constant_override("separation", 6)
	_player_vessel_section.add_child(pv_row)
	var pv_lbl := Label.new()
	pv_lbl.text = "挂载魂器"
	pv_lbl.custom_minimum_size = Vector2(72, 0)
	pv_row.add_child(pv_lbl)
	_player_vessel_opt = OptionButton.new()
	_player_vessel_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_vessel_opt.item_selected.connect(_on_player_vessel_selected)
	pv_row.add_child(_player_vessel_opt)

	var jump_vessel_btn := Button.new()
	jump_vessel_btn.text = "↗"
	jump_vessel_btn.focus_mode = Control.FOCUS_NONE
	jump_vessel_btn.tooltip_text = "跳到「魂器 Vessel」编辑当前挂载的魂器"
	jump_vessel_btn.pressed.connect(func() -> void:
		var v_entry := _selected_attached_vessel_entry()
		var vid := String(v_entry.get("id", ""))
		if vid.is_empty():
			status_changed.emit("请先选择一个挂载魂器", true)
			return
		open_vessel_requested.emit(vid)
	)
	pv_row.add_child(jump_vessel_btn)

	_attached_vessel_scale_row = HBoxContainer.new()
	_attached_vessel_scale_row.visible = false
	_attached_vessel_scale_row.add_theme_constant_override("separation", 6)
	_player_vessel_section.add_child(_attached_vessel_scale_row)
	var vs_lbl := Label.new()
	vs_lbl.text = "魂器缩放"
	vs_lbl.custom_minimum_size = Vector2(72, 0)
	_attached_vessel_scale_row.add_child(vs_lbl)
	_attached_vessel_scale_slider = HSlider.new()
	_attached_vessel_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_attached_vessel_scale_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_attached_vessel_scale_slider.min_value = 0.2
	_attached_vessel_scale_slider.max_value = 3.0
	_attached_vessel_scale_slider.step = 0.05
	_attached_vessel_scale_slider.value = 1.0
	_attached_vessel_scale_slider.value_changed.connect(_on_attached_vessel_scale_changed)
	_attached_vessel_scale_row.add_child(_attached_vessel_scale_slider)
	_attached_vessel_scale_val = Label.new()
	_attached_vessel_scale_val.custom_minimum_size = Vector2(40, 0)
	_attached_vessel_scale_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_attached_vessel_scale_val.text = "1.00"
	_attached_vessel_scale_row.add_child(_attached_vessel_scale_val)
	var vs_save_btn := Button.new()
	vs_save_btn.text = "保存"
	vs_save_btn.tooltip_text = "保存当前挂载魂器的 visual_scale 到 .tres"
	vs_save_btn.pressed.connect(_on_save_attached_vessel_pressed)
	_attached_vessel_scale_row.add_child(vs_save_btn)


func _build_monster_header(vbox: VBoxContainer) -> void:
	_monster_only_box = VBoxContainer.new()
	_monster_only_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_monster_only_box)

	_monster_only_box.add_child(HSeparator.new())
	_add_section_title(_monster_only_box, "基础属性 · 类型与 AI")

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	_monster_only_box.add_child(header)

	_icon_rect = TextureRect.new()
	_icon_rect.custom_minimum_size = Vector2(40, 40)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	header.add_child(_icon_rect)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "怪物显示名"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(func(t: String) -> void:
		if _syncing_ui or current_monster() == null:
			return
		current_monster().display_name = t
		_refresh_subject_dropdown_label(_current_idx)
		_mark_dirty()
	)
	header.add_child(_name_edit)


func _add_monster_stats() -> void:
	_kind_opt = _add_option_row(_monster_only_box, "阵营类型", UNIT_KIND_LABELS, func(idx: int) -> void:
		if _syncing_ui or current_monster() == null:
			return
		current_monster().unit_kind = idx as MonsterData.UnitKind
		_refresh_subject_dropdown_label(_current_idx)
		_stage.refresh_visuals()
		_mark_dirty()
	)
	_tier_opt = _add_option_row(_monster_only_box, "阶位 Tier", TIER_LABELS, func(idx: int) -> void:
		if _syncing_ui or current_monster() == null:
			return
		current_monster().tier = idx as MonsterData.Tier
		_mark_dirty()
	)
	_hp_spin = _add_spin_row(
			_monster_only_box,
			"每级血量",
			WorkbenchTheme.NumericRange.new(1.0, 50000.0, 10.0),
		func(v: float) -> void:
			if _syncing_ui or current_monster() == null:
				return
			current_monster().health_per_level = v
			_mark_dirty()
	)
	_speed_spin = _add_spin_row(
			_monster_only_box,
			"移速 (px/s)",
			WorkbenchTheme.NumericRange.new(0.0, 500.0, 0.5),
		func(v: float) -> void:
			if _syncing_ui or current_monster() == null:
				return
			current_monster().move_speed = v
			_mark_dirty()
	)
	_add_radius_control()


func _add_radius_control() -> void:
	_radius_spin = _add_spin_row(
			_monster_only_box,
			"碰撞半径 (px)",
			WorkbenchTheme.NumericRange.new(2.0, 128.0, 0.5),
		func(v: float) -> void:
			if _syncing_ui or current_monster() == null:
				return
			var before := _capture_visual_snapshot()
			current_monster().body_radius = v
			_undo_stack.push("调整碰撞半径", before, _capture_visual_snapshot(), "body_radius")
			_stage.refresh_visuals()
			_mark_dirty()
	)


func _add_monster_behavior() -> void:
	_move_opt = _add_option_row(_monster_only_box, "走位风格", MOVE_STYLE_LABELS, func(idx: int) -> void:
		if _syncing_ui or current_monster() == null:
			return
		current_monster().movement_style = idx as MonsterData.MovementStyle
		_mark_dirty()
	)
	_engage_ring_opt = _add_option_row(
			_monster_only_box, "交战环", ENGAGE_RING_LABELS,
		func(idx: int) -> void:
		if _syncing_ui or current_monster() == null:
			return
		current_monster().engage_ring = idx
		_stage.refresh_visuals()
		_mark_dirty()
	)
	_ai_opt = _add_option_row(_monster_only_box, "攻击 AI", ATTACK_AI_LABELS, func(idx: int) -> void:
		if _syncing_ui or current_monster() == null:
			return
		current_monster().attack_ai = idx as MonsterData.AttackAI
		_mark_dirty()
	)


func _build_soul_section() -> void:
	_monster_only_box.add_child(HSeparator.new())
	_soul_section = SectionScript.new("魂灵配置 (soul_entries)", false, "0 项")
	_monster_only_box.add_child(_soul_section)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 6)
	_soul_section.content.add_child(add_row)

	_soul_add_opt = OptionButton.new()
	_soul_add_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_soul_add_opt.pressed.connect(refresh_soul_dropdown)
	add_row.add_child(_soul_add_opt)

	var add_btn := Button.new()
	add_btn.text = "+ 添加"
	add_btn.pressed.connect(_on_add_soul_pressed)
	add_row.add_child(add_btn)

	_soul_list_box = VBoxContainer.new()
	_soul_list_box.add_theme_constant_override("separation", 6)
	_soul_section.content.add_child(_soul_list_box)


func _build_right_panel() -> void:
	_right_panel = PanelContainer.new()
	_right_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_right_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_right_panel.offset_left = -350
	_right_panel.offset_right = -10
	_right_panel.offset_top = 98
	_right_panel.offset_bottom = -12
	add_child(_right_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	_add_visual_controls(vbox)
	_add_debris_controls(vbox)

	_add_preview_controls(vbox)

	vbox.add_child(HSeparator.new())
	_anim_section = SectionScript.new("动画参数 (UnitAnimConfig)", false, "默认")
	vbox.add_child(_anim_section)
	var anim_box := _anim_section.content

	_add_animation_sliders(anim_box)

	_add_flash_controls(anim_box)

	_add_curve_controls(anim_box)


func _add_visual_controls(vbox: VBoxContainer) -> void:
	var vis_header := HBoxContainer.new()
	vbox.add_child(vis_header)
	var vis_title := Label.new()
	vis_title.text = "3D 表现标定"
	vis_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vis_title.add_theme_font_size_override("font_size", 14)
	vis_title.add_theme_color_override("font_color", TITLE_COLOR)
	vis_header.add_child(vis_title)
	var reset_vis_btn := Button.new()
	reset_vis_btn.text = "重置"
	reset_vis_btn.tooltip_text = "将视觉缩放与受击高度恢复为默认值（保留碎块颜色）"
	reset_vis_btn.pressed.connect(_on_reset_visual_pressed)
	vis_header.add_child(reset_vis_btn)

	var scale_pair := _add_slider_row(
			vbox,
			"视觉缩放",
			WorkbenchTheme.NumericRange.new(0.2, 6.0, 0.05),
		func(v: float) -> void:
			if _syncing_ui:
				return
			var before := _capture_visual_snapshot()
			var m := current_monster()
			if m != null:
				m.visual_scale = v
			else:
				var ch := _current_player_def()
				if ch != null and ch.profile != null:
					ch.profile.visual_scale = v
			_undo_stack.push("调整视觉缩放", before, _capture_visual_snapshot(), "visual_scale")
			_stage.refresh_visuals()
			_refresh_top_height_label()
			_mark_dirty()
	)
	_scale_slider = scale_pair[0]
	_scale_val = scale_pair[1]

	var hit_pair := _add_slider_row(
			vbox,
			"受击高度 (m)",
			WorkbenchTheme.NumericRange.new(0.1, 4.0, 0.05),
		func(v: float) -> void:
			if _syncing_ui or current_monster() == null:
				return
			var before := _capture_visual_snapshot()
			current_monster().hit_height = v
			_undo_stack.push("调整受击高度", before, _capture_visual_snapshot(), "hit_height")
			_stage.refresh_visuals()
			_refresh_top_height_label()
			_mark_dirty()
	)
	_hit_slider = hit_pair[0]
	_hit_val = hit_pair[1]

	_top_height_lbl = Label.new()
	_top_height_lbl.add_theme_font_size_override("font_size", 12)
	_top_height_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.92, 0.95))
	_top_height_lbl.text = "模型顶高: -"
	vbox.add_child(_top_height_lbl)


func _add_debris_controls(vbox: VBoxContainer) -> void:
	var debris_row := HBoxContainer.new()
	debris_row.add_theme_constant_override("separation", 6)
	vbox.add_child(debris_row)
	var d_lbl := Label.new()
	d_lbl.text = "碎块颜色"
	d_lbl.custom_minimum_size = Vector2(96, 0)
	debris_row.add_child(d_lbl)
	_debris_picker = ColorPickerButton.new()
	_debris_picker.custom_minimum_size = Vector2(64, 24)
	_debris_picker.color_changed.connect(func(c: Color) -> void:
		if _syncing_ui or current_monster() == null:
			return
		var before := _capture_visual_snapshot()
		current_monster().debris_color = c
		_undo_stack.push("调整碎块颜色", before, _capture_visual_snapshot(), "debris_color")
		_mark_dirty()
	)
	debris_row.add_child(_debris_picker)

	var shatter_btn := Button.new()
	shatter_btn.text = "模拟死亡"
	shatter_btn.tooltip_text = "隐藏本体并触发碎块爆散、击杀音效与震屏，约 1.1 秒后自动重生"
	shatter_btn.pressed.connect(func() -> void: _stage.trigger_shatter())
	debris_row.add_child(shatter_btn)

	var flash_btn := Button.new()
	flash_btn.text = "受击闪白"
	flash_btn.pressed.connect(func() -> void: _stage.trigger_hit_flash())
	debris_row.add_child(flash_btn)


func _add_preview_controls(vbox: VBoxContainer) -> void:
	vbox.add_child(HSeparator.new())
	var preview_sec := SectionScript.new("攻击动作预览", false, "Space 挥砍")
	vbox.add_child(preview_sec)
	var preview_box := preview_sec.content

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 4)
	preview_box.add_child(mode_row)
	for pair in [
			["待机", StudioStage.AnimMode.IDLE],
			["移动", StudioStage.AnimMode.MOVE],
			["循环攻", StudioStage.AnimMode.ATTACK_LOOP],
			["单次攻", StudioStage.AnimMode.SINGLE_ATTACK],
	]:
		var btn := Button.new()
		btn.text = String(pair[0])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var m_val: StudioStage.AnimMode = pair[1]
		btn.pressed.connect(func() -> void: _stage.set_anim_mode(m_val))
		mode_row.add_child(btn)

	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 4)
	preview_box.add_child(spd_row)
	var spd_lbl := Label.new()
	spd_lbl.text = "播放倍率"
	spd_lbl.custom_minimum_size = Vector2(76, 0)
	spd_row.add_child(spd_lbl)
	for s_val in [0.25, 0.5, 1.0]:
		var sb := Button.new()
		sb.text = "%sx" % str(s_val)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rate: float = s_val
		sb.pressed.connect(func() -> void: _stage.set_time_scale(rate))
		spd_row.add_child(sb)

	var u_pair := _add_slider_row(
			preview_box,
			"手动攻击 u",
			WorkbenchTheme.NumericRange.new(0.0, 1.0, 0.01),
		func(v: float) -> void:
			if _syncing_ui:
				return
			_stage.set_manual_u(v)
	)
	_manual_u_slider = u_pair[0]
	_manual_u_val = u_pair[1]

	_phase_label = Label.new()
	_phase_label.text = "待机 / 间隔"
	_phase_label.add_theme_color_override("font_color", FRIEND_COLOR)
	preview_box.add_child(_phase_label)


func _add_animation_sliders(anim_box: VBoxContainer) -> void:
	_hop_check = CheckBox.new()
	_hop_check.text = "跳跃同步位移 (hop_move_sync)"
	_hop_check.toggled.connect(func(on: bool) -> void:
		if _syncing_ui:
			return
		var cfg := _ensure_anim_config()
		if cfg != null:
			cfg.hop_move_sync = on
			_mark_dirty()
	)
	anim_box.add_child(_hop_check)

	var anim_specs: Array[Array] = [
		["move_phase_scale", "移动相位倍率", 0.5, 10.0, 0.05],
		["attack_speed", "攻击速率", 0.4, 6.0, 0.05],
		["attack_impact_u", "命中判定帧 u", 0.1, 0.9, 0.01],
		["flash_decay", "闪白衰减", 1.0, 15.0, 0.1],
		["move_amp", "移动幅度", 0.0, 3.0, 0.05],
		["move_freq", "移动频率", 0.2, 3.0, 0.05],
		["idle_sway", "待机呼吸", 0.0, 3.0, 0.05],
		["attack_windup", "蓄力结束 u", 0.1, 0.6, 0.01],
		["attack_strike", "爆发结束 u", 0.3, 0.95, 0.01],
		["attack_lunge", "前扑幅度", 0.0, 3.0, 0.05],
		["flash_intensity", "闪光强度", 0.0, 2.5, 0.05],
	]
	for spec in anim_specs:
		var prop_name := String(spec[0])
		var pair := _add_slider_row(
				anim_box,
				String(spec[1]),
				WorkbenchTheme.NumericRange.new(float(spec[2]), float(spec[3]), float(spec[4])),
			func(v: float) -> void:
				if _syncing_ui:
					return
				var cfg := _ensure_anim_config()
				if cfg != null:
					cfg.set(prop_name, v)
					_stage.refresh_visuals()
					_mark_dirty()
		)
		_anim_sliders[prop_name] = pair[0]
		_anim_val_labels[prop_name] = pair[1]


func _add_flash_controls(anim_box: VBoxContainer) -> void:
	var f_row := HBoxContainer.new()
	f_row.add_theme_constant_override("separation", 6)
	anim_box.add_child(f_row)
	var f_lbl := Label.new()
	f_lbl.text = "受击闪光色"
	f_lbl.custom_minimum_size = Vector2(96, 0)
	f_row.add_child(f_lbl)
	_flash_picker = ColorPickerButton.new()
	_flash_picker.custom_minimum_size = Vector2(64, 24)
	_flash_picker.color_changed.connect(func(c: Color) -> void:
		if _syncing_ui:
			return
		var cfg := _ensure_anim_config()
		if cfg != null:
			cfg.flash_color = c
			_stage.refresh_visuals()
			_mark_dirty()
	)
	f_row.add_child(_flash_picker)

	var reset_btn := Button.new()
	reset_btn.text = "恢复默认动画"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.pressed.connect(_on_reset_anim_pressed)
	f_row.add_child(reset_btn)


func _add_curve_controls(anim_box: VBoxContainer) -> void:
	_curve_status_lbl = Label.new()
	_curve_status_lbl.text = "自定义曲线: 0/12（可在 Inspector 编辑 *_anim.tres）"
	_curve_status_lbl.add_theme_font_size_override("font_size", 12)
	_curve_status_lbl.add_theme_color_override("font_color", SUB_COLOR)
	anim_box.add_child(_curve_status_lbl)

	var curve_row := HBoxContainer.new()
	curve_row.add_theme_constant_override("separation", 6)
	anim_box.add_child(curve_row)

	var gen_curves_btn := Button.new()
	gen_curves_btn.text = "生成默认曲线"
	gen_curves_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gen_curves_btn.pressed.connect(func() -> void:
		var cfg := _ensure_anim_config()
		if cfg == null:
			return
		cfg.populate_default_curves()
		_refresh_curve_status(cfg)
		_stage.refresh_visuals()
		_mark_dirty()
		status_changed.emit("已写入默认动画曲线到 UnitAnimConfig", false)
	)
	curve_row.add_child(gen_curves_btn)

	var clear_curves_btn := Button.new()
	clear_curves_btn.text = "清除自定义曲线"
	clear_curves_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_curves_btn.pressed.connect(func() -> void:
		var cfg := _ensure_anim_config()
		if cfg == null:
			return
		cfg.clear_custom_curves()
		_refresh_curve_status(cfg)
		_stage.refresh_visuals()
		_mark_dirty()
		status_changed.emit("已清除自定义曲线并回退公式采样", false)
	)
	curve_row.add_child(clear_curves_btn)


func _build_create_dialog() -> void:
	_create_dialog = PanelContainer.new()
	_create_dialog.visible = false
	_create_dialog.z_index = 60
	_create_dialog.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_create_dialog)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(380, 0)
	vbox.add_theme_constant_override("separation", 8)
	_create_dialog.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title_lbl := Label.new()
	title_lbl.text = "新建怪物 / 伙伴"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_color_override("font_color", TITLE_COLOR)
	hdr.add_child(title_lbl)
	var x_btn := Button.new()
	x_btn.text = "×"
	x_btn.pressed.connect(func() -> void: _create_dialog.visible = false)
	hdr.add_child(x_btn)

	_new_id_edit = LineEdit.new()
	_new_id_edit.placeholder_text = "英文 ID（如 fire_wolf，自动补 _monster）"
	vbox.add_child(_new_id_edit)

	_new_name_edit = LineEdit.new()
	_new_name_edit.placeholder_text = "显示名（如 烈焰狼）"
	vbox.add_child(_new_name_edit)

	_new_kind_opt = _add_option_row(vbox, "阵营类型", UNIT_KIND_LABELS, func(_i: int) -> void: pass)
	_new_tier_opt = _add_option_row(vbox, "阶位 Tier", TIER_LABELS, func(_i: int) -> void: pass)

	_new_err_label = Label.new()
	_new_err_label.add_theme_color_override("font_color", WARN_COLOR)
	vbox.add_child(_new_err_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)
	var cancel_btn := Button.new()
	cancel_btn.text = "取消"
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.pressed.connect(func() -> void: _create_dialog.visible = false)
	btn_row.add_child(cancel_btn)
	var ok_btn := Button.new()
	ok_btn.text = "创建并注册 mod.json"
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(_on_confirm_create_monster)
	btn_row.add_child(ok_btn)


func _add_option_row(
		parent: Control,
		label_text: String,
		items: Array[String],
		cb: Callable
) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		opt.add_item(item)
	opt.item_selected.connect(cb)
	row.add_child(opt)
	return opt


func _add_spin_row(
		parent: Control,
		label_text: String,
		limits: WorkbenchTheme.NumericRange,
		cb: Callable
) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var spin := SpinBox.new()
	spin.min_value = limits.minimum
	spin.max_value = limits.maximum
	spin.step = limits.step
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.value_changed.connect(cb)
	row.add_child(spin)
	return spin


func _add_slider_row(
		parent: Control,
		label_text: String,
		limits: WorkbenchTheme.NumericRange,
		cb: Callable
) -> Array[Control]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = limits.minimum
	slider.max_value = limits.maximum
	slider.step = limits.step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(44, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val_lbl)
	slider.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.2f" % v
		cb.call(v)
	)
	return [slider, val_lbl]


func refresh_soul_dropdown() -> void:
	if _data == null or _soul_add_opt == null:
		return
	var prev_id := ""
	if _soul_add_opt.selected >= 0 and _soul_add_opt.selected < _data.souls.size():
		prev_id = String(_data.souls[_soul_add_opt.selected].get("id", ""))
	_data.reload_souls()
	_soul_add_opt.clear()
	var restore_idx: int = 0
	for i in range(_data.souls.size()):
		var entry := _data.souls[i]
		_soul_add_opt.add_item(String(entry.get("label", "Soul")))
		if not prev_id.is_empty() and String(entry.get("id", "")) == prev_id:
			restore_idx = i
	if _soul_add_opt.item_count > 0:
		_soul_add_opt.select(restore_idx)


func _populate_dropdowns() -> void:
	_subject_opt.clear()
	for i in range(_subject_entries.size()):
		_subject_opt.add_item(_format_subject_item(i))
	_soul_add_opt.clear()
	for s in _data.souls:
		_soul_add_opt.add_item(String(s.get("label", "Soul")))
	if _player_vessel_opt != null:
		var prev_idx := _player_vessel_opt.selected
		_player_vessel_opt.clear()
		_player_vessel_opt.add_item("不挂载")
		for v in _data.vessels:
			_player_vessel_opt.add_item(String(v.get("label", "Vessel")))
		if prev_idx >= 0 and prev_idx < _player_vessel_opt.item_count:
			_player_vessel_opt.select(prev_idx)
		elif _player_vessel_opt.item_count > 1:
			_player_vessel_opt.select(1)
		else:
			_player_vessel_opt.select(0)


func _format_subject_item(idx: int) -> String:
	var s := _subject_entries[idx]
	if String(s.get("kind", "")) == "player":
		var ch := s.get("char_def") as CharacterDefinition
		return "[Player] %s (%s)" % [ch.display_name, String(ch.id)]
	var entry: Dictionary = s.get("entry", {})
	var m := entry.get("resource") as MonsterData
	var tag: String = (
			"[Friend]"
			if m.unit_kind == MonsterData.UnitKind.FRIEND
			else ("[Both]" if m.unit_kind == MonsterData.UnitKind.BOTH else "[Enemy]")
	)
	var disp: String = m.display_name if not m.display_name.is_empty() else String(entry.get("id", ""))
	return "%s %s (%s)" % [tag, disp, String(entry.get("id", ""))]


func _refresh_subject_dropdown_label(idx: int) -> void:
	if idx >= 0 and idx < _subject_opt.item_count:
		_subject_opt.set_item_text(idx, _format_subject_item(idx))


func select_subject(idx: int) -> void:
	if idx < 0 or idx >= _subject_entries.size():
		return
	trial_stop_requested.emit()
	_undo_stack.clear()
	_current_idx = idx
	_subject_opt.select(idx)
	subject_changed.emit(current_subject_label())
	var s := _subject_entries[idx]
	if String(s.get("kind", "")) == "player":
		var ch := s.get("char_def") as CharacterDefinition
		_stage.set_player_profile(ch.profile)
		_sync_ui_from_player(ch)
		_mark_dirty(false)
		status_changed.emit("已载入主角 %s" % ch.display_name, false)
	else:
		var entry: Dictionary = s.get("entry", {})
		var m := entry.get("resource") as MonsterData
		_stage.set_monster(m)
		_sync_ui_from_monster()
		_mark_dirty(false)
		status_changed.emit("已载入 %s" % String(entry.get("id", "")), false)


func _selected_attached_vessel_entry() -> Dictionary:
	if _player_vessel_opt == null:
		return {}
	var sel := _player_vessel_opt.selected
	if sel <= 0:
		return {}
	var v_idx := sel - 1
	if v_idx >= 0 and v_idx < _data.vessels.size():
		return _data.vessels[v_idx]
	return {}


func _on_player_vessel_selected(_idx: int) -> void:
	_apply_selected_player_vessel()


func _on_attached_vessel_scale_changed(v: float) -> void:
	if _syncing_ui:
		return
	var entry := _selected_attached_vessel_entry()
	var vessel := entry.get("resource") as SoulVesselData
	if vessel == null:
		return
	vessel.visual_scale = v
	if _attached_vessel_scale_val != null:
		_attached_vessel_scale_val.text = "%.2f" % v


func _on_save_attached_vessel_pressed() -> void:
	var entry := _selected_attached_vessel_entry()
	if entry.is_empty():
		return
	var res := _data.save_vessel(entry)
	if bool(res.get("ok", false)):
		status_changed.emit(String(res.get("message", "已保存魂器")), false)
	else:
		status_changed.emit(String(res.get("message", "保存魂器失败")), true)


func _apply_selected_player_vessel() -> void:
	var entry := _selected_attached_vessel_entry()
	var v_res := entry.get("resource") as SoulVesselData if not entry.is_empty() else null
	_stage.set_attached_vessel(v_res)
	if _attached_vessel_scale_row != null:
		_attached_vessel_scale_row.visible = (v_res != null)
	if v_res != null and _attached_vessel_scale_slider != null:
		_syncing_ui = true
		_attached_vessel_scale_slider.value = v_res.visual_scale
		if _attached_vessel_scale_val != null:
			_attached_vessel_scale_val.text = "%.2f" % v_res.visual_scale
		_syncing_ui = false


func _sync_ui_from_player(ch: CharacterDefinition) -> void:
	_monster_only_box.visible = false
	_player_info_lbl.visible = true
	_player_vessel_section.visible = true
	_player_info_lbl.text = "主角模型预览模式（支持挂接魂器漂浮预览、缩放、动作、受击闪白；点「保存 .tres」可保存 visual_scale）"
	_syncing_ui = true
	_scale_slider.value = ch.profile.visual_scale
	_scale_val.text = "%.2f" % ch.profile.visual_scale
	_hit_slider.editable = false
	_hit_slider.value = 0.85
	_hit_val.text = "0.85"
	_debris_picker.disabled = true
	_syncing_ui = false
	_apply_selected_player_vessel()
	_refresh_top_height_label()
	_audit_label.text = "主角模式"
	_audit_label.add_theme_color_override("font_color", FRIEND_COLOR)


func _sync_ui_from_monster() -> void:
	var m := current_monster()
	if m == null:
		return
	_monster_only_box.visible = true
	_player_info_lbl.visible = false
	_player_vessel_section.visible = false
	_hit_slider.editable = true
	_debris_picker.disabled = false
	_syncing_ui = true
	_icon_rect.texture = m.icon
	_name_edit.text = m.display_name
	_kind_opt.select(int(m.unit_kind))
	_tier_opt.select(int(m.tier))
	_hp_spin.value = m.health_per_level
	_speed_spin.value = m.move_speed
	_radius_spin.value = m.body_radius
	_move_opt.select(int(m.movement_style))
	_engage_ring_opt.select(clampi(m.engage_ring, 0, NineRings.RING_COUNT))
	_ai_opt.select(int(m.attack_ai))

	_scale_slider.value = m.visual_scale
	_scale_val.text = "%.2f" % m.visual_scale
	_hit_slider.value = m.hit_height
	_hit_val.text = "%.2f" % m.hit_height
	_debris_picker.color = m.debris_color

	var cfg := _stage.active_anim_config()
	_hop_check.button_pressed = cfg.hop_move_sync
	_flash_picker.color = cfg.flash_color
	for prop_name in _anim_sliders.keys():
		var val := float(cfg.get(prop_name))
		(_anim_sliders[prop_name] as HSlider).value = val
		(_anim_val_labels[prop_name] as Label).text = "%.2f" % val
	_manual_u_slider.value = cfg.attack_impact_u
	_manual_u_val.text = "%.2f" % cfg.attack_impact_u
	_refresh_curve_status(cfg)
	_syncing_ui = false
	_refresh_top_height_label()
	_rebuild_soul_list_ui()
	if _anim_section != null:
		var has_custom := m.anim_config != null
		_anim_section.set_badge(
				"已自定义" if has_custom else "默认",
				ThemeLib.WARN_COLOR if has_custom else ThemeLib.MUTED_COLOR
		)
	_refresh_audit()


func _refresh_top_height_label() -> void:
	if _top_height_lbl == null:
		return
	var top_h := _stage.get_mesh_top_height()
	if top_h <= 0.001:
		_top_height_lbl.text = "模型顶高: 未绑定 3D 模型"
		return
	var hh := current_monster().hit_height if current_monster() != null else 0.85
	var pct := roundi(hh / top_h * 100.0)
	_top_height_lbl.text = "模型头顶最高点: %.2f m（受击高度占 %d%%）" % [top_h, pct]


func _mark_dirty(is_dirty: bool = true) -> void:
	_dirty = is_dirty
	dirty_changed.emit(_dirty)
	if _save_btn != null:
		_save_btn.text = "保存 .tres *" if _dirty else "保存 .tres"
		_save_btn.modulate = WARN_COLOR if _dirty else Color.WHITE
	if current_monster() != null:
		_refresh_audit()


func _refresh_audit() -> void:
	if _audit_label == null or current_monster() == null:
		return
	var warnings := _data.collect_audit_warnings(current_monster())
	if warnings.is_empty():
		_audit_label.text = "✓ 校验通过"
		_audit_label.add_theme_color_override("font_color", OK_COLOR)
		_audit_label.tooltip_text = "所有基础字段、图标、3D 模型、动画与魂灵均已配置"
	else:
		_audit_label.text = "⚠ %d 项提示" % warnings.size()
		_audit_label.add_theme_color_override("font_color", WARN_COLOR)
		_audit_label.tooltip_text = "\n".join(warnings)


func _rebuild_soul_list_ui() -> void:
	for child in _soul_list_box.get_children():
		child.queue_free()
	var m := current_monster()
	if m == null:
		if _soul_section != null:
			_soul_section.set_badge("—", ThemeLib.MUTED_COLOR)
		return
	if _soul_section != null:
		var cnt := m.soul_entries.size()
		_soul_section.set_badge(
				"%d 项" % cnt if cnt > 0 else "空",
				ThemeLib.ACTIVE_TAB_COLOR if cnt > 0 else ThemeLib.MUTED_COLOR
		)
	if m.soul_entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "（尚未配置魂灵，请在上方选择并添加）"
		empty_lbl.add_theme_color_override("font_color", SUB_COLOR)
		_soul_list_box.add_child(empty_lbl)
		return
	for i in range(m.soul_entries.size()):
		var entry := m.soul_entries[i]
		if entry == null:
			continue
		var card := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.13, 0.16, 0.21, 0.85)
		sb.set_corner_radius_all(4)
		sb.set_content_margin_all(6)
		card.add_theme_stylebox_override("panel", sb)
		_soul_list_box.add_child(card)

		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		card.add_child(box)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 4)
		box.add_child(top)

		var soul_res := _data.find_soul(entry.soul_id)
		_add_soul_header(top, m, i, entry, soul_res)

		_add_soul_drop_controls(box, entry, soul_res)


func _add_soul_header(
		top: HBoxContainer,
		m: MonsterData,
		i: int,
		entry: MonsterSoulEntry,
		soul_res: SoulData
) -> void:
	var s_name: String = (
			soul_res.item_name
			if (soul_res != null and not soul_res.item_name.is_empty())
			else String(entry.soul_id)
	)
	if s_name.is_empty():
		s_name = "未命名魂灵"
	var name_lbl := Label.new()
	name_lbl.text = "%d. %s" % [i + 1, s_name]
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_lbl)

	var row_idx := i
	var sid := String(entry.soul_id)
	var jump_soul_btn := Button.new()
	jump_soul_btn.text = "↗"
	jump_soul_btn.focus_mode = Control.FOCUS_NONE
	jump_soul_btn.tooltip_text = "跳到「魂灵 Soul」查看 %s" % s_name
	jump_soul_btn.pressed.connect(func() -> void:
		if not sid.is_empty():
			open_soul_requested.emit(sid)
	)
	top.add_child(jump_soul_btn)

	var up_btn := Button.new()
	up_btn.text = "↑"
	up_btn.disabled = (i == 0)
	up_btn.pressed.connect(func() -> void: _move_soul_entry(row_idx, -1))
	top.add_child(up_btn)

	var dn_btn := Button.new()
	dn_btn.text = "↓"
	dn_btn.disabled = (i == m.soul_entries.size() - 1)
	dn_btn.pressed.connect(func() -> void: _move_soul_entry(row_idx, 1))
	top.add_child(dn_btn)

	var del_btn := Button.new()
	del_btn.text = "×"
	del_btn.pressed.connect(func() -> void: _remove_soul_entry(row_idx))
	top.add_child(del_btn)


func _add_soul_drop_controls(
		box: VBoxContainer,
		entry: MonsterSoulEntry,
		soul_res: SoulData
) -> void:
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 6)
	box.add_child(bot)

	var sum_lbl := Label.new()
	sum_lbl.text = _data.format_soul_summary(soul_res)
	sum_lbl.add_theme_font_size_override("font_size", 12)
	sum_lbl.add_theme_color_override("font_color", SUB_COLOR)
	sum_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot.add_child(sum_lbl)

	var drop_lbl := Label.new()
	drop_lbl.text = "掉率"
	drop_lbl.add_theme_font_size_override("font_size", 12)
	bot.add_child(drop_lbl)

	var drop_spin := SpinBox.new()
	drop_spin.min_value = 0.0
	drop_spin.max_value = 1.0
	drop_spin.step = 0.05
	drop_spin.value = entry.drop_chance
	drop_spin.custom_minimum_size = Vector2(74, 0)
	drop_spin.value_changed.connect(func(v: float) -> void:
		entry.drop_chance = v
		_mark_dirty()
	)
	bot.add_child(drop_spin)


func _on_add_soul_pressed() -> void:
	var m := current_monster()
	var s_idx := _soul_add_opt.selected
	if m == null or s_idx < 0 or s_idx >= _data.souls.size():
		return
	var soul := _data.souls[s_idx].get("resource") as SoulData
	if soul == null:
		return
	var entry := MonsterSoulEntry.new()
	entry.soul_id = StringName(String(_data.souls[s_idx].get("id", "")))
	entry.drop_chance = 0.2
	m.soul_entries.append(entry)
	_rebuild_soul_list_ui()
	_stage.refresh_visuals()
	_mark_dirty()


func _move_soul_entry(idx: int, delta: int) -> void:
	var m := current_monster()
	if m == null:
		return
	var target := idx + delta
	if target < 0 or target >= m.soul_entries.size():
		return
	var tmp := m.soul_entries[idx]
	m.soul_entries[idx] = m.soul_entries[target]
	m.soul_entries[target] = tmp
	_rebuild_soul_list_ui()
	_mark_dirty()


func _remove_soul_entry(idx: int) -> void:
	var m := current_monster()
	if m == null or idx < 0 or idx >= m.soul_entries.size():
		return
	m.soul_entries.remove_at(idx)
	_rebuild_soul_list_ui()
	_stage.refresh_visuals()
	_mark_dirty()


func _ensure_anim_config() -> UnitAnimConfig:
	var m := current_monster()
	if m == null:
		return null
	if m.anim_config == null:
		m.anim_config = UnitAnimConfig.new()
	return m.anim_config


func _on_reset_visual_pressed() -> void:
	var before := _capture_visual_snapshot()
	var m := current_monster()
	if m != null:
		var def := MonsterData.new()
		m.visual_scale = def.visual_scale
		m.hit_height = def.hit_height
		_sync_ui_from_monster()
	else:
		var ch := _current_player_def()
		if ch != null and ch.profile != null:
			ch.profile.visual_scale = 1.0
			_sync_ui_from_player(ch)
	var pushed := _undo_stack.push("重置 3D 表现标定", before, _capture_visual_snapshot())
	if not pushed:
		status_changed.emit("3D 表现标定已是默认值", false)
		return
	_stage.refresh_visuals()
	_mark_dirty()
	action_toast_requested.emit("已重置 3D 表现标定", "info", "撤销", undo_last, 4.5)


func _on_reset_anim_pressed() -> void:
	var m := current_monster()
	if m == null:
		return
	var def := UnitAnimConfig.new()
	var cfg := _ensure_anim_config()
	cfg.move_phase_scale = def.move_phase_scale
	cfg.hop_move_sync = def.hop_move_sync
	cfg.attack_speed = def.attack_speed
	cfg.attack_impact_u = def.attack_impact_u
	cfg.flash_decay = def.flash_decay
	cfg.move_amp = def.move_amp
	cfg.move_freq = def.move_freq
	cfg.idle_sway = def.idle_sway
	cfg.attack_windup = def.attack_windup
	cfg.attack_strike = def.attack_strike
	cfg.attack_lunge = def.attack_lunge
	cfg.flash_color = def.flash_color
	cfg.flash_intensity = def.flash_intensity
	cfg.clear_custom_curves()
	_sync_ui_from_monster()
	_stage.refresh_visuals()
	_mark_dirty()


func _refresh_curve_status(cfg: UnitAnimConfig) -> void:
	if _curve_status_lbl == null:
		return
	var cnt := cfg.custom_curve_count() if cfg != null else 0
	_curve_status_lbl.text = "自定义曲线: %d/12（可在 Inspector 编辑 *_anim.tres）" % cnt


func _on_save_pressed() -> void:
	var s := _current_subject()
	if String(s.get("kind", "")) == "player":
		var ch := _current_player_def()
		if ch != null and ch.profile != null and not ch.profile.resource_path.is_empty():
			var err := ResourceSaver.save(ch.profile, ch.profile.resource_path)
			if err == OK:
				_mark_dirty(false)
				status_changed.emit("已保存主角配置 %s" % ch.profile.resource_path.get_file(), false)
			else:
				status_changed.emit("保存主角配置失败 (err=%d)" % err, true)
		return
	var entry: Dictionary = s.get("entry", {})
	var res := _data.save_monster(entry)
	if bool(res.get("ok", false)):
		_mark_dirty(false)
		status_changed.emit(String(res.get("message", "保存成功")), false)
	else:
		status_changed.emit(String(res.get("message", "保存失败")), true)


func _open_create_dialog() -> void:
	_new_id_edit.text = ""
	_new_name_edit.text = ""
	_new_kind_opt.select(0)
	_new_tier_opt.select(0)
	_new_err_label.text = ""
	_create_dialog.size = Vector2(400, 250)
	_create_dialog.position = (get_viewport_rect().size - _create_dialog.size) * 0.5
	_create_dialog.visible = true


func _on_confirm_create_monster() -> void:
	var res := _data.create_new_monster(
			_new_id_edit.text,
			_new_name_edit.text,
			_new_kind_opt.selected as MonsterData.UnitKind,
			_new_tier_opt.selected as MonsterData.Tier
	)
	if not bool(res.get("ok", false)):
		_new_err_label.text = String(res.get("message", "创建失败"))
		return
	_create_dialog.visible = false
	var new_id := String(res.get("id", ""))
	reload_subjects(0)
	for i in range(_subject_entries.size()):
		var s := _subject_entries[i]
		if String(s.get("kind", "")) == "monster" and String((s.get("entry", {}) as Dictionary).get("id", "")) == new_id:
			select_subject(i)
			break
	status_changed.emit(String(res.get("message", "创建成功")), false)


func get_palette_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(_subject_entries.size()):
		var sub: Dictionary = _subject_entries[i]
		var kind := String(sub.get("kind", "monster"))
		if kind == "player":
			var ch := sub.get("char_def") as CharacterDefinition
			if ch != null and ch.profile != null:
				var pname := String(ch.display_name)
				out.append({
					"subject_idx": i,
					"category": "主角",
					"title": pname,
					"hint": "主角标定",
					"keywords": "player character 主角 %s %s" % [pname, String(ch.id)],
				})
		else:
			var entry: Dictionary = sub.get("entry", {})
			var m := entry.get("resource") as MonsterData
			if m != null:
				var mname := m.display_name if not m.display_name.is_empty() else String(entry.get("id", ""))
				var mid := String(entry.get("id", ""))
				out.append({
					"subject_idx": i,
					"category": "怪物",
					"title": mname,
					"hint": mid,
					"keywords": "monster enemy 怪物 %s %s" % [mname, mid],
				})
	return out


func _capture_visual_snapshot() -> Dictionary:
	var m := current_monster()
	if m != null:
		return {
			"kind": "monster",
			"visual_scale": m.visual_scale,
			"hit_height": m.hit_height,
			"body_radius": m.body_radius,
			"debris_color": m.debris_color,
		}
	var ch := _current_player_def()
	if ch != null and ch.profile != null:
		return {
			"kind": "player",
			"visual_scale": ch.profile.visual_scale,
		}
	return {}


func _apply_visual_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	if String(snap.get("kind", "")) == "monster":
		var m := current_monster()
		if m == null:
			return
		m.visual_scale = float(snap.get("visual_scale", m.visual_scale))
		m.hit_height = float(snap.get("hit_height", m.hit_height))
		m.body_radius = float(snap.get("body_radius", m.body_radius))
		m.debris_color = snap.get("debris_color", m.debris_color) as Color
		_sync_ui_from_monster()
	else:
		var ch := _current_player_def()
		if ch == null or ch.profile == null:
			return
		ch.profile.visual_scale = float(snap.get("visual_scale", ch.profile.visual_scale))
		_sync_ui_from_player(ch)
	_stage.refresh_visuals()
	_refresh_top_height_label()
	_mark_dirty()


func undo_last() -> void:
	var step := _undo_stack.pop_undo()
	if step.is_empty():
		status_changed.emit("没有可撤销的标定修改", true)
		return
	_apply_visual_snapshot(step["before"] as Dictionary)
	status_changed.emit("已撤销：%s" % String(step.get("label", "")), false)


func redo_last() -> void:
	var step := _undo_stack.pop_redo()
	if step.is_empty():
		status_changed.emit("没有可重做的标定修改", true)
		return
	_apply_visual_snapshot(step["after"] as Dictionary)
	status_changed.emit("已重做：%s" % String(step.get("label", "")), false)


func current_subject_label() -> String:
	var m := current_monster()
	if m != null:
		return m.display_name if not m.display_name.is_empty() else "当前怪物"
	var ch := _current_player_def()
	if ch != null:
		return "主角 · %s" % String(ch.display_name)
	return "未选中"


func cycle_monster_subject() -> String:
	var monster_indices: Array[int] = []
	for i in range(_subject_entries.size()):
		if String(_subject_entries[i].get("kind", "monster")) == "monster":
			monster_indices.append(i)
	if monster_indices.is_empty():
		return current_subject_label()
	var pos := monster_indices.find(_current_idx)
	var next_idx := monster_indices[(pos + 1) % monster_indices.size()]
	select_subject(next_idx)
	return current_subject_label()
