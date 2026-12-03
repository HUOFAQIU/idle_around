class_name MonsterStudio
extends Control

const PANEL_BG := Color(0.08, 0.10, 0.13, 0.88)
const PANEL_BORDER := Color(0.30, 0.36, 0.44, 0.92)
const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)
const OK_COLOR := Color(0.45, 0.92, 0.58, 1.0)
const WARN_COLOR := Color(1.0, 0.78, 0.35, 1.0)
const FRIEND_COLOR := Color(0.45, 0.90, 1.0, 1.0)

const UNIT_KIND_LABELS: Array[String] = ["Enemy (敌方)", "Friend (伙伴)", "Both (通用)"]
const TIER_LABELS: Array[String] = ["Mob (小怪)", "Elite (精英)", "Boss (首领)"]
const MOVE_STYLE_LABELS: Array[String] = ["Chase (直追)", "Orbit (绕圈)", "Hold Range (保持射程)"]
const ATTACK_AI_LABELS: Array[String] = [
	"Nearest (最近目标)",
	"Lowest HP (优先残血)",
	"Highest Tier (优先高阶)",
	"Guard Player (护卫主角)",
	"Support Player (辅助主角)",
]

const StudioData := preload("res://engine_tools/monster_studio/monster_studio_data.gd")
const StudioStage := preload("res://engine_tools/monster_studio/monster_studio_stage.gd")
const StudioSandbox := preload("res://engine_tools/monster_studio/monster_studio_sandbox.gd")
const StudioTable := preload("res://engine_tools/monster_studio/monster_studio_table.gd")

var _data := StudioData.new()
var _stage := StudioStage.new()
var _sandbox := StudioSandbox.new()
var _table_win: StudioTable
var _trial_btn: Button
var _swarm_chk: CheckButton
var _current_idx: int = -1
var _dirty: bool = false
var _syncing_ui: bool = false

var _monster_opt: OptionButton
var _map_opt: OptionButton
var _save_btn: Button
var _weather_btn: Button
var _audit_label: Label
var _status_label: Label
var _phase_label: Label

var _icon_rect: TextureRect
var _name_edit: LineEdit
var _kind_opt: OptionButton
var _tier_opt: OptionButton
var _hp_spin: SpinBox
var _speed_spin: SpinBox
var _radius_spin: SpinBox
var _move_opt: OptionButton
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
var _anim_sliders: Dictionary = {}
var _anim_val_labels: Dictionary = {}

var _create_dialog: PanelContainer
var _new_id_edit: LineEdit
var _new_name_edit: LineEdit
var _new_kind_opt: OptionButton
var _new_tier_opt: OptionButton
var _new_err_label: Label


func _ready() -> void:
	_stage.setup(self)
	_data.reload_all()
	_build_top_bar()
	_build_left_panel()
	_build_right_panel()
	_build_bottom_hint()
	_build_create_dialog()
	_table_win = StudioTable.new()
	add_child(_table_win)
	_table_win.setup(_data)
	_table_win.edit_monster_requested.connect(_select_monster)
	_table_win.data_modified.connect(func(msg: String) -> void:
		_populate_dropdowns()
		if _current_idx >= 0:
			_select_monster(_current_idx)
		_set_status(msg)
	)
	_populate_dropdowns()
	if not _data.maps.is_empty():
		_select_map(0)
	if not _data.monsters.is_empty():
		_select_monster(0)
	_update_weather_btn()


func _exit_tree() -> void:
	_sandbox.stop()


func _process(delta: float) -> void:
	if _sandbox.is_active():
		_sandbox.step(delta, _stage.get_time_scale(), _stage.get_view_height())
		if _status_label != null:
			_status_label.text = _sandbox.get_summary()
			_status_label.add_theme_color_override("font_color", FRIEND_COLOR)
		return
	_stage.step(delta)
	if _phase_label != null:
		_phase_label.text = _stage.current_attack_phase_label()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_S and (ke.ctrl_pressed or ke.meta_pressed):
				_on_save_pressed()
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_SPACE:
				_stage.trigger_single_attack()
				get_viewport().set_input_as_handled()
				return
	_stage.handle_viewport_input(event)


func _current_entry() -> Dictionary:
	if _current_idx < 0 or _current_idx >= _data.monsters.size():
		return {}
	return _data.monsters[_current_idx]


func _current_monster() -> MonsterData:
	return _current_entry().get("resource") as MonsterData


func _mark_dirty(is_dirty: bool = true) -> void:
	_dirty = is_dirty
	if _save_btn != null:
		_save_btn.text = "保存 .tres *" if _dirty else "保存 .tres"
		_save_btn.modulate = WARN_COLOR if _dirty else Color.WHITE
	_refresh_audit()


func _refresh_audit() -> void:
	if _audit_label == null:
		return
	var warnings := _data.collect_audit_warnings(_current_monster())
	if warnings.is_empty():
		_audit_label.text = "✓ 校验通过"
		_audit_label.add_theme_color_override("font_color", OK_COLOR)
		_audit_label.tooltip_text = "所有基础字段、图标、3D 模型、动画与魂灵均已配置"
	else:
		_audit_label.text = "⚠ %d 项提示" % warnings.size()
		_audit_label.add_theme_color_override("font_color", WARN_COLOR)
		_audit_label.tooltip_text = "\n".join(warnings)


func _set_status(msg: String, is_warn: bool = false) -> void:
	if _status_label == null:
		return
	_status_label.text = msg
	_status_label.add_theme_color_override("font_color", WARN_COLOR if is_warn else OK_COLOR)


func _make_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _add_section_title(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", TITLE_COLOR)
	parent.add_child(lbl)


func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 10
	panel.offset_right = -10
	panel.offset_top = 8
	panel.offset_bottom = 52
	add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	panel.add_child(hbox)

	var title := Label.new()
	title.text = "Monster Studio"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	hbox.add_child(title)

	_monster_opt = OptionButton.new()
	_monster_opt.custom_minimum_size = Vector2(210, 0)
	_monster_opt.item_selected.connect(_select_monster)
	hbox.add_child(_monster_opt)

	var new_btn := Button.new()
	new_btn.text = "+ 新建怪物"
	new_btn.pressed.connect(_open_create_dialog)
	hbox.add_child(new_btn)

	_save_btn = Button.new()
	_save_btn.text = "保存 .tres"
	_save_btn.pressed.connect(_on_save_pressed)
	hbox.add_child(_save_btn)

	_audit_label = Label.new()
	_audit_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_audit_label.text = "✓ 校验通过"
	hbox.add_child(_audit_label)

	var sep := VSeparator.new()
	hbox.add_child(sep)

	var map_lbl := Label.new()
	map_lbl.text = "场地:"
	map_lbl.add_theme_color_override("font_color", SUB_COLOR)
	hbox.add_child(map_lbl)

	_map_opt = OptionButton.new()
	_map_opt.custom_minimum_size = Vector2(120, 0)
	_map_opt.item_selected.connect(_select_map)
	hbox.add_child(_map_opt)

	_weather_btn = Button.new()
	_weather_btn.text = "天气"
	_weather_btn.pressed.connect(func() -> void:
		_stage.cycle_weather()
		_update_weather_btn()
	)
	hbox.add_child(_weather_btn)

	for preset in [["特写", 6.0], ["中景", 11.0], ["战场", 24.0]]:
		var b := Button.new()
		b.text = String(preset[0])
		var h_val: float = float(preset[1])
		b.pressed.connect(func() -> void: _stage.set_view_height(h_val))
		hbox.add_child(b)

	var guides_chk := CheckButton.new()
	guides_chk.text = "辅助线"
	guides_chk.button_pressed = true
	guides_chk.toggled.connect(func(on: bool) -> void: _stage.set_guides_visible(on))
	hbox.add_child(guides_chk)

	var dummy_chk := CheckButton.new()
	dummy_chk.text = "木桩"
	dummy_chk.button_pressed = true
	dummy_chk.toggled.connect(func(on: bool) -> void: _stage.set_dummy_visible(on))
	hbox.add_child(dummy_chk)

	_swarm_chk = CheckButton.new()
	_swarm_chk.text = "5只群聚"
	_swarm_chk.button_pressed = false
	_swarm_chk.toggled.connect(func(on: bool) -> void: _stage.set_swarm_mode(on))
	hbox.add_child(_swarm_chk)

	_trial_btn = Button.new()
	_trial_btn.text = "▶ 实战试跑"
	_trial_btn.pressed.connect(_on_toggle_trial)
	hbox.add_child(_trial_btn)

	var table_btn := Button.new()
	table_btn.text = "数值总表"
	table_btn.pressed.connect(func() -> void:
		if _table_win != null:
			_table_win.open_table()
	)
	hbox.add_child(table_btn)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.text = ""
	hbox.add_child(_status_label)


func _build_left_panel() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 10
	panel.offset_right = 330
	panel.offset_top = 60
	panel.offset_bottom = -38
	add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	_add_section_title(vbox, "基础属性 · 类型与 AI")

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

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
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().display_name = t
		_refresh_monster_dropdown_label(_current_idx)
		_mark_dirty()
	)
	header.add_child(_name_edit)

	_kind_opt = _add_option_row(vbox, "阵营类型", UNIT_KIND_LABELS, func(idx: int) -> void:
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().unit_kind = idx as MonsterData.UnitKind
		_refresh_monster_dropdown_label(_current_idx)
		_stage.refresh_visuals()
		_mark_dirty()
	)
	_tier_opt = _add_option_row(vbox, "阶位 Tier", TIER_LABELS, func(idx: int) -> void:
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().tier = idx as MonsterData.Tier
		_mark_dirty()
	)
	_hp_spin = _add_spin_row(vbox, "每级血量", 1.0, 50000.0, 10.0, func(v: float) -> void:
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().health_per_level = v
		_mark_dirty()
	)
	_speed_spin = _add_spin_row(vbox, "移速 (px/s)", 0.0, 500.0, 0.5, func(v: float) -> void:
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().move_speed = v
		_mark_dirty()
	)
	_radius_spin = _add_spin_row(vbox, "碰撞半径 (px)", 2.0, 128.0, 0.5, func(v: float) -> void:
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().body_radius = v
		_stage.refresh_visuals()
		_mark_dirty()
	)
	_move_opt = _add_option_row(vbox, "走位风格", MOVE_STYLE_LABELS, func(idx: int) -> void:
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().movement_style = idx as MonsterData.MovementStyle
		_mark_dirty()
	)
	_ai_opt = _add_option_row(vbox, "攻击 AI", ATTACK_AI_LABELS, func(idx: int) -> void:
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().attack_ai = idx as MonsterData.AttackAI
		_mark_dirty()
	)

	vbox.add_child(HSeparator.new())
	_add_section_title(vbox, "魂灵配置 (soul_entries)")

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 6)
	vbox.add_child(add_row)

	_soul_add_opt = OptionButton.new()
	_soul_add_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_row.add_child(_soul_add_opt)

	var add_btn := Button.new()
	add_btn.text = "+ 添加"
	add_btn.pressed.connect(_on_add_soul_pressed)
	add_row.add_child(add_btn)

	_soul_list_box = VBoxContainer.new()
	_soul_list_box.add_theme_constant_override("separation", 6)
	vbox.add_child(_soul_list_box)


func _build_right_panel() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -350
	panel.offset_right = -10
	panel.offset_top = 60
	panel.offset_bottom = -38
	add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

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

	var scale_pair := _add_slider_row(vbox, "视觉缩放", 0.2, 4.0, 0.05, func(v: float) -> void:
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().visual_scale = v
		_stage.refresh_visuals()
		_refresh_top_height_label()
		_mark_dirty()
	)
	_scale_slider = scale_pair[0]
	_scale_val = scale_pair[1]

	var hit_pair := _add_slider_row(vbox, "受击高度 (m)", 0.1, 4.0, 0.05, func(v: float) -> void:
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().hit_height = v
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
		if _syncing_ui or _current_monster() == null:
			return
		_current_monster().debris_color = c
		_mark_dirty()
	)
	debris_row.add_child(_debris_picker)

	var shatter_btn := Button.new()
	shatter_btn.text = "模拟死亡"
	shatter_btn.tooltip_text = "隐藏怪物本体并触发碎块爆散、击杀音效与震屏，约 1.1 秒后自动重生"
	shatter_btn.pressed.connect(func() -> void: _stage.trigger_shatter())
	debris_row.add_child(shatter_btn)

	var flash_btn := Button.new()
	flash_btn.text = "受击闪白"
	flash_btn.pressed.connect(func() -> void: _stage.trigger_hit_flash())
	debris_row.add_child(flash_btn)

	vbox.add_child(HSeparator.new())
	_add_section_title(vbox, "攻击动作预览")

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 4)
	vbox.add_child(mode_row)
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
	vbox.add_child(spd_row)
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

	var u_pair := _add_slider_row(vbox, "手动攻击 u", 0.0, 1.0, 0.01, func(v: float) -> void:
		if _syncing_ui:
			return
		_stage.set_manual_u(v)
	)
	_manual_u_slider = u_pair[0]
	_manual_u_val = u_pair[1]

	_phase_label = Label.new()
	_phase_label.text = "待机 / 间隔"
	_phase_label.add_theme_color_override("font_color", FRIEND_COLOR)
	vbox.add_child(_phase_label)

	vbox.add_child(HSeparator.new())
	_add_section_title(vbox, "动画参数 (UnitAnimConfig)")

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
	vbox.add_child(_hop_check)

	var anim_specs: Array = [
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
			vbox,
			String(spec[1]),
			float(spec[2]),
			float(spec[3]),
			float(spec[4]),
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

	var f_row := HBoxContainer.new()
	f_row.add_theme_constant_override("separation", 6)
	vbox.add_child(f_row)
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


func _build_bottom_hint() -> void:
	var lbl := Label.new()
	lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lbl.offset_left = 14
	lbl.offset_right = -14
	lbl.offset_top = -30
	lbl.offset_bottom = -6
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.92))
	lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.09, 0.9))
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = "左键拖动旋转 · 滚轮缩放镜头 · Space 单次攻击 · Ctrl+S 保存 · 红/绿环=碰撞半径 · 蓝环=魂灵射程 · 黄十字=受击高度 · 品红菱形=头顶最高点"
	add_child(lbl)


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


func _add_option_row(parent: Control, label_text: String, items: Array[String], cb: Callable) -> OptionButton:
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


func _add_spin_row(parent: Control, label_text: String, min_v: float, max_v: float, step_v: float, cb: Callable) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var spin := SpinBox.new()
	spin.min_value = min_v
	spin.max_value = max_v
	spin.step = step_v
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.value_changed.connect(cb)
	row.add_child(spin)
	return spin


func _add_slider_row(parent: Control, label_text: String, min_v: float, max_v: float, step_v: float, cb: Callable) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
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


func _populate_dropdowns() -> void:
	_monster_opt.clear()
	for i in range(_data.monsters.size()):
		_monster_opt.add_item(_format_monster_item(i))
	_map_opt.clear()
	for m in _data.maps:
		_map_opt.add_item(String(m.get("label", "Map")))
	_soul_add_opt.clear()
	for s in _data.souls:
		_soul_add_opt.add_item(String(s.get("label", "Soul")))


func _format_monster_item(idx: int) -> String:
	var entry := _data.monsters[idx]
	var m := entry.get("resource") as MonsterData
	var tag: String = "[Friend]" if m.unit_kind == MonsterData.UnitKind.FRIEND else ("[Both]" if m.unit_kind == MonsterData.UnitKind.BOTH else "[Enemy]")
	var disp: String = m.display_name if not m.display_name.is_empty() else String(entry.get("id", ""))
	return "%s %s (%s)" % [tag, disp, String(entry.get("id", ""))]


func _refresh_monster_dropdown_label(idx: int) -> void:
	if idx >= 0 and idx < _monster_opt.item_count:
		_monster_opt.set_item_text(idx, _format_monster_item(idx))


func _select_map(idx: int) -> void:
	if idx < 0 or idx >= _data.maps.size():
		return
	var map_res := _data.maps[idx].get("resource") as MapData
	_stage.load_map(map_res)
	_update_weather_btn()


func _update_weather_btn() -> void:
	if _weather_btn != null:
		var lbl := _stage.get_weather_label()
		_weather_btn.text = "天气: %s" % lbl if not lbl.is_empty() else "切换天气"


func _select_monster(idx: int) -> void:
	if idx < 0 or idx >= _data.monsters.size():
		return
	if _sandbox.is_active():
		_stop_trial()
	_current_idx = idx
	_monster_opt.select(idx)
	var m := _current_monster()
	_stage.set_monster(m)
	_sync_ui_from_monster()
	_mark_dirty(false)
	_set_status("已载入 %s" % String(_current_entry().get("id", "")))


func _sync_ui_from_monster() -> void:
	var m := _current_monster()
	if m == null:
		return
	_syncing_ui = true
	_icon_rect.texture = m.icon
	_name_edit.text = m.display_name
	_kind_opt.select(int(m.unit_kind))
	_tier_opt.select(int(m.tier))
	_hp_spin.value = m.health_per_level
	_speed_spin.value = m.move_speed
	_radius_spin.value = m.body_radius
	_move_opt.select(int(m.movement_style))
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
	_syncing_ui = false
	_refresh_top_height_label()
	_rebuild_soul_list_ui()
	_refresh_audit()


func _refresh_top_height_label() -> void:
	if _top_height_lbl == null:
		return
	var m := _current_monster()
	var top_h := _stage.get_mesh_top_height()
	if m == null or top_h <= 0.001:
		_top_height_lbl.text = "模型顶高: 未绑定 3D 模型"
		return
	var pct := roundi(m.hit_height / top_h * 100.0)
	_top_height_lbl.text = "模型头顶最高点: %.2f m（受击高度占 %d%%）" % [top_h, pct]


func _rebuild_soul_list_ui() -> void:
	for child in _soul_list_box.get_children():
		child.queue_free()
	var m := _current_monster()
	if m == null:
		return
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

		var s_name: String = entry.soul.item_name if (entry.soul != null and not entry.soul.item_name.is_empty()) else "未命名魂灵"
		var name_lbl := Label.new()
		name_lbl.text = "%d. %s" % [i + 1, s_name]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_lbl)

		var row_idx := i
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

		var bot := HBoxContainer.new()
		bot.add_theme_constant_override("separation", 6)
		box.add_child(bot)

		var sum_lbl := Label.new()
		sum_lbl.text = _data.format_soul_summary(entry.soul)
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
	var m := _current_monster()
	var s_idx := _soul_add_opt.selected
	if m == null or s_idx < 0 or s_idx >= _data.souls.size():
		return
	var soul := _data.souls[s_idx].get("resource") as SoulData
	if soul == null:
		return
	var entry := MonsterSoulEntry.new()
	entry.soul = soul
	entry.drop_chance = 0.2
	m.soul_entries.append(entry)
	_rebuild_soul_list_ui()
	_stage.refresh_visuals()
	_mark_dirty()


func _move_soul_entry(idx: int, delta: int) -> void:
	var m := _current_monster()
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
	var m := _current_monster()
	if m == null or idx < 0 or idx >= m.soul_entries.size():
		return
	m.soul_entries.remove_at(idx)
	_rebuild_soul_list_ui()
	_stage.refresh_visuals()
	_mark_dirty()


func _ensure_anim_config() -> UnitAnimConfig:
	var m := _current_monster()
	if m == null:
		return null
	if m.anim_config == null:
		m.anim_config = UnitAnimConfig.new()
	return m.anim_config


func _on_reset_visual_pressed() -> void:
	var m := _current_monster()
	if m == null:
		return
	var def := MonsterData.new()
	m.visual_scale = def.visual_scale
	m.hit_height = def.hit_height
	_sync_ui_from_monster()
	_stage.refresh_visuals()
	_mark_dirty()
	_set_status("已重置 3D 表现标定")


func _on_reset_anim_pressed() -> void:
	var m := _current_monster()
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
	_sync_ui_from_monster()
	_stage.refresh_visuals()
	_mark_dirty()


func _on_save_pressed() -> void:
	var res := _data.save_monster(_current_entry())
	if bool(res.get("ok", false)):
		_mark_dirty(false)
		_set_status(String(res.get("message", "保存成功")))
	else:
		_set_status(String(res.get("message", "保存失败")), true)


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
	_populate_dropdowns()
	for i in range(_data.monsters.size()):
		if String(_data.monsters[i].get("id", "")) == new_id:
			_select_monster(i)
			break
	_set_status(String(res.get("message", "创建成功")))


func _on_toggle_trial() -> void:
	if _sandbox.is_active():
		_stop_trial()
	else:
		_start_trial()


func _start_trial() -> void:
	var m := _current_monster()
	if m == null:
		return
	_stage.set_preview_visible(false)
	var cnt := 5 if (_swarm_chk != null and _swarm_chk.button_pressed) else 1
	_stage.set_view_height(18.0)
	_sandbox.start(self, _stage.get_view(), m, cnt)
	if _trial_btn != null:
		_trial_btn.text = "■ 停止试跑"
		_trial_btn.modulate = WARN_COLOR


func _stop_trial() -> void:
	_sandbox.stop()
	_stage.set_preview_visible(true)
	if _trial_btn != null:
		_trial_btn.text = "▶ 实战试跑"
		_trial_btn.modulate = Color.WHITE
	_set_status("已切回静态标定模式")
