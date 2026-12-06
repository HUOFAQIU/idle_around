class_name GameWorkbench
extends Control

enum TabMode {
	MONSTER,
	FX,
	SOUL,
	VESSEL,
	SCANLINE,
}

const PANEL_BG := Color(0.08, 0.10, 0.13, 0.90)
const PANEL_BORDER := Color(0.30, 0.36, 0.44, 0.92)
const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)
const OK_COLOR := Color(0.45, 0.92, 0.58, 1.0)
const WARN_COLOR := Color(1.0, 0.78, 0.35, 1.0)
const ACTIVE_TAB_COLOR := Color(0.45, 0.90, 1.0, 1.0)

const StudioData := preload("res://engine_tools/workbench/monster/workbench_monster_data.gd")
const StudioStage := preload("res://engine_tools/workbench/workbench_stage.gd")
const StudioSandbox := preload("res://engine_tools/workbench/monster/workbench_sandbox.gd")
const StudioTable := preload("res://engine_tools/workbench/monster/workbench_monster_table.gd")
const MonsterPanelScript := preload("res://engine_tools/workbench/monster/monster_panel.gd")
const FxPanelScript := preload("res://engine_tools/workbench/fx/fx_panel.gd")
const ScanlinePanelScript := preload("res://engine_tools/workbench/scanline/scanline_panel.gd")
const SoulViewScript := preload("res://engine_tools/workbench/soul/soul_studio_view.gd")
const VesselViewScript := preload("res://engine_tools/workbench/vessel/vessel_studio_view.gd")

var _data := StudioData.new()
var _stage := StudioStage.new()
var _sandbox := StudioSandbox.new()
var _table_win: StudioTable

var _active_tab: TabMode = TabMode.MONSTER
var _tab_buttons: Dictionary = {}

var _monster_panel: MonsterPanelScript
var _fx_panel: FxPanelScript
var _scanline_panel: ScanlinePanelScript
var _soul_overlay: PanelContainer
var _soul_view: Control
var _vessel_overlay: PanelContainer
var _vessel_view: Control

var _stage_controls_box: HBoxContainer
var _map_opt: OptionButton
var _weather_btn: Button
var _trial_btn: Button
var _status_label: Label
var _hint_label: Label


func _ready() -> void:
	_stage.setup(self)
	_data.reload_all()
	_build_top_bar()

	_monster_panel = MonsterPanelScript.new()
	add_child(_monster_panel)
	_monster_panel.setup(_data, _stage)
	_monster_panel.status_changed.connect(_set_status)
	_monster_panel.trial_stop_requested.connect(func() -> void:
		if _sandbox.is_active():
			_stop_trial()
	)

	_fx_panel = FxPanelScript.new()
	add_child(_fx_panel)
	_fx_panel.setup(_stage)
	_fx_panel.status_changed.connect(_set_status)

	_scanline_panel = ScanlinePanelScript.new()
	add_child(_scanline_panel)
	_scanline_panel.setup()
	_scanline_panel.status_changed.connect(_set_status)

	_soul_overlay = _build_full_overlay()
	_soul_view = SoulViewScript.new() as Control
	_soul_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_soul_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_soul_overlay.add_child(_soul_view)

	_vessel_overlay = _build_full_overlay()
	_vessel_view = VesselViewScript.new() as Control
	_vessel_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vessel_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vessel_overlay.add_child(_vessel_view)

	_build_bottom_hint()

	_table_win = StudioTable.new()
	add_child(_table_win)
	_table_win.setup(_data)
	_table_win.edit_monster_requested.connect(func(idx: int) -> void:
		_switch_tab(TabMode.MONSTER)
		_monster_panel.select_monster_by_index(idx)
	)
	_table_win.data_modified.connect(func(msg: String) -> void:
		_monster_panel.reload_subjects()
		_set_status(msg)
	)

	_populate_maps()
	if not _data.maps.is_empty():
		_select_map(0)
	_update_weather_btn()
	_switch_tab(TabMode.MONSTER)


func _exit_tree() -> void:
	_sandbox.stop()


func _process(delta: float) -> void:
	if _sandbox.is_active():
		_sandbox.step(delta, _stage.get_time_scale(), _stage.get_view_height())
		_stage.refresh_nine_rings_overlay()
		if _status_label != null:
			_status_label.text = _sandbox.get_summary()
			_status_label.add_theme_color_override("font_color", ACTIVE_TAB_COLOR)
		return
	if _active_tab == TabMode.MONSTER or _active_tab == TabMode.FX:
		_stage.step(delta)
		_monster_panel.step_ui()
		_fx_panel.step(delta)
	elif _active_tab == TabMode.SCANLINE:
		_scanline_panel.step(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_S and (ke.ctrl_pressed or ke.meta_pressed) and _active_tab == TabMode.MONSTER:
				_monster_panel.save_current()
				get_viewport().set_input_as_handled()
				return
			if _active_tab == TabMode.FX and _fx_panel.handle_shortcut(ke):
				get_viewport().set_input_as_handled()
				return
			if ke.keycode == KEY_SPACE and (_active_tab == TabMode.MONSTER or _active_tab == TabMode.FX):
				_stage.trigger_single_attack()
				get_viewport().set_input_as_handled()
				return
	if _active_tab == TabMode.MONSTER or _active_tab == TabMode.FX:
		_stage.handle_viewport_input(event)


func _make_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _build_full_overlay() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 10
	panel.offset_right = -10
	panel.offset_top = 60
	panel.offset_bottom = -38
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	panel.visible = false
	add_child(panel)
	return panel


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
	hbox.add_theme_constant_override("separation", 6)
	panel.add_child(hbox)

	var title := Label.new()
	title.text = "Workbench"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	hbox.add_child(title)

	for spec in [
		[TabMode.MONSTER, "怪物/主角"],
		[TabMode.FX, "特效 Cue"],
		[TabMode.SOUL, "魂灵 Soul"],
		[TabMode.VESSEL, "魂器 Vessel"],
		[TabMode.SCANLINE, "扫描线测试"],
	]:
		var mode: TabMode = spec[0]
		var btn := Button.new()
		btn.text = String(spec[1])
		btn.pressed.connect(func() -> void: _switch_tab(mode))
		hbox.add_child(btn)
		_tab_buttons[mode] = btn

	hbox.add_child(VSeparator.new())

	_stage_controls_box = HBoxContainer.new()
	_stage_controls_box.add_theme_constant_override("separation", 6)
	hbox.add_child(_stage_controls_box)

	_map_opt = OptionButton.new()
	_map_opt.custom_minimum_size = Vector2(110, 0)
	_map_opt.item_selected.connect(_select_map)
	_stage_controls_box.add_child(_map_opt)

	_weather_btn = Button.new()
	_weather_btn.text = "天气"
	_weather_btn.pressed.connect(func() -> void:
		_stage.cycle_weather()
		_update_weather_btn()
	)
	_stage_controls_box.add_child(_weather_btn)

	var closeup_btn := Button.new()
	closeup_btn.text = "特写"
	closeup_btn.pressed.connect(func() -> void: _stage.set_view_height(6.0))
	_stage_controls_box.add_child(closeup_btn)

	var battle_view_btn := Button.new()
	battle_view_btn.text = "战场"
	battle_view_btn.pressed.connect(func() -> void: _stage.reset_to_battle_view())
	_stage_controls_box.add_child(battle_view_btn)

	_stage_controls_box.add_child(VSeparator.new())

	var grass_chk := CheckButton.new()
	grass_chk.text = "草地"
	grass_chk.button_pressed = true
	grass_chk.toggled.connect(func(on: bool) -> void: _stage.set_grass_visible(on))
	_stage_controls_box.add_child(grass_chk)

	var guides_chk := CheckButton.new()
	guides_chk.text = "辅助线"
	guides_chk.button_pressed = false
	guides_chk.toggled.connect(func(on: bool) -> void: _stage.set_guides_visible(on))
	_stage_controls_box.add_child(guides_chk)

	var nine_rings_chk := CheckButton.new()
	nine_rings_chk.text = "九环"
	nine_rings_chk.tooltip_text = "显示/隐藏九环范围参考线（青=近一~近三 / 黄=中一~中三 / 橙=远一~远三）"
	nine_rings_chk.button_pressed = false
	nine_rings_chk.toggled.connect(func(on: bool) -> void: _stage.set_nine_rings_visible(on))
	_stage_controls_box.add_child(nine_rings_chk)

	var dummy_chk := CheckButton.new()
	dummy_chk.text = "木桩"
	dummy_chk.button_pressed = true
	dummy_chk.toggled.connect(func(on: bool) -> void: _stage.set_dummy_visible(on))
	_stage_controls_box.add_child(dummy_chk)

	_stage_controls_box.add_child(VSeparator.new())

	_trial_btn = Button.new()
	_trial_btn.text = "▶ 实战试跑"
	_trial_btn.pressed.connect(_on_toggle_trial)
	_stage_controls_box.add_child(_trial_btn)

	var table_btn := Button.new()
	table_btn.text = "总表"
	table_btn.pressed.connect(func() -> void:
		if _table_win != null:
			_table_win.open_table()
	)
	_stage_controls_box.add_child(table_btn)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.clip_text = true
	hbox.add_child(_status_label)


func _build_bottom_hint() -> void:
	_hint_label = Label.new()
	_hint_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_label.offset_left = 14
	_hint_label.offset_right = -14
	_hint_label.offset_top = -30
	_hint_label.offset_bottom = -6
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 0.92))
	_hint_label.add_theme_color_override("font_outline_color", Color(0.04, 0.06, 0.09, 0.9))
	_hint_label.add_theme_constant_override("outline_size", 3)
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint_label)


func _switch_tab(mode: TabMode) -> void:
	var prev_tab := _active_tab
	if _sandbox.is_active() and mode != TabMode.MONSTER:
		_stop_trial()
	_active_tab = mode
	for m in _tab_buttons.keys():
		var b := _tab_buttons[m] as Button
		b.modulate = ACTIVE_TAB_COLOR if m == mode else Color.WHITE

	var is_3d := (mode == TabMode.MONSTER or mode == TabMode.FX)
	_stage_controls_box.visible = is_3d
	_monster_panel.visible = (mode == TabMode.MONSTER)
	_fx_panel.visible = (mode == TabMode.FX)
	_soul_overlay.visible = (mode == TabMode.SOUL)
	_vessel_overlay.visible = (mode == TabMode.VESSEL)
	_scanline_panel.visible = (mode == TabMode.SCANLINE)

	if prev_tab == TabMode.SOUL or prev_tab == TabMode.VESSEL:
		if mode == TabMode.MONSTER:
			_data.reload_all()
			_monster_panel.reload_subjects()
		elif mode == TabMode.SCANLINE:
			_scanline_panel.reload_data()
	elif mode == TabMode.MONSTER:
		_monster_panel.refresh_soul_dropdown()

	if mode == TabMode.SOUL and _soul_view.has_method("on_tab_shown"):
		_soul_view.call("on_tab_shown")
	elif mode == TabMode.VESSEL and _vessel_view.has_method("on_tab_shown"):
		_vessel_view.call("on_tab_shown")
	elif mode == TabMode.SCANLINE:
		_scanline_panel.reload_data()

	_update_hint_text()


func _update_hint_text() -> void:
	match _active_tab:
		TabMode.MONSTER:
			_hint_label.text = "左键拖动旋转 · Space 单次攻击 · Ctrl+S 保存 · 红/绿环=碰撞半径 · 蓝环=交战环范围 · 黄十字=受击高度 · 品红菱形=头顶最高点"
		TabMode.FX:
			_hint_label.text = "1~9 触发对应 Cue · R 重播上次特效 · Space 挥砍 · 左键拖动旋转 · 勾选「打在当前怪物身上」可直接核对受击高度落点"
		TabMode.SCANLINE:
			_hint_label.text = "左侧选择魂器并摆入多颗魂灵测试同屏冷却扫光 · 中间 2.5x 特写检验透明边缘 over 合成与冰冻霜边 · 右侧可实时调参并复制参数"
		TabMode.SOUL:
			_hint_label.text = "左侧浏览魂灵库 · 中右直接编写 Tooltip 草稿并实时预览，点「复制给 AI」即可发给 AI 核对落地"
		TabMode.VESSEL:
			_hint_label.text = "魂器编辑器（保存后切回「扫描线测试」自动热刷新）"


func _populate_maps() -> void:
	_map_opt.clear()
	for m in _data.maps:
		_map_opt.add_item(String(m.get("label", "Map")))


func _select_map(idx: int) -> void:
	if idx < 0 or idx >= _data.maps.size():
		return
	var map_res := _data.maps[idx].get("resource") as MapData
	_stage.load_map(map_res)
	_update_weather_btn()


func _update_weather_btn() -> void:
	if _weather_btn != null:
		var lbl := _stage.get_weather_label()
		_weather_btn.text = "天气:%s" % lbl if not lbl.is_empty() else "天气"


func _set_status(msg: String, is_warn: bool = false) -> void:
	if _status_label == null:
		return
	_status_label.text = msg
	_status_label.add_theme_color_override("font_color", WARN_COLOR if is_warn else OK_COLOR)


func _on_toggle_trial() -> void:
	if _sandbox.is_active():
		_stop_trial()
	else:
		_start_trial()


func _start_trial() -> void:
	var m := _monster_panel.current_monster()
	if m == null:
		_set_status("主角预览模式暂不开启敌怪试跑，请先切回任意怪物/伙伴", true)
		return
	_stage.set_preview_visible(false)
	_stage.reset_to_battle_view()
	_sandbox.start(self, _stage.get_view(), m, 1)
	_trial_btn.text = "■ 停止试跑"
	_trial_btn.modulate = WARN_COLOR


func _stop_trial() -> void:
	_sandbox.stop()
	_stage.set_preview_visible(true)
	_trial_btn.text = "▶ 实战试跑"
	_trial_btn.modulate = Color.WHITE
	_set_status("已切回静态标定模式")
