class_name GameWorkbench
extends Control

enum TabMode {
	MONSTER,
	FX,
	SOUL,
	VESSEL,
	SCANLINE,
}

const ThemeLib := preload("res://engine_tools/workbench/ui/workbench_theme.gd")
const ToastHostScript := preload("res://engine_tools/workbench/ui/workbench_toast_host.gd")
const PaletteScript := preload("res://engine_tools/workbench/ui/workbench_command_palette.gd")

const StudioData := preload("res://engine_tools/workbench/monster/workbench_monster_data.gd")
const StudioStage := preload("res://engine_tools/workbench/workbench_stage.gd")
const StudioSandbox := preload("res://engine_tools/workbench/monster/workbench_sandbox.gd")
const StudioTable := preload("res://engine_tools/workbench/monster/workbench_monster_table.gd")
const MonsterPanelScript := preload("res://engine_tools/workbench/monster/workbench_monster_panel.gd")
const FxPanelScript := preload("res://engine_tools/workbench/fx/workbench_fx_panel.gd")
const ScanlinePanelScript := preload("res://engine_tools/workbench/scanline/workbench_scanline_panel.gd")
const SoulViewScript := preload("res://engine_tools/workbench/soul/soul_studio_view.gd")
const VesselViewScript := preload("res://engine_tools/workbench/vessel/vessel_studio_view.gd")

const TAB_TITLES: Dictionary = {
	TabMode.MONSTER: "怪物/主角",
	TabMode.FX: "特效 Cue",
	TabMode.SOUL: "魂灵 Soul",
	TabMode.VESSEL: "魂器 Vessel",
	TabMode.SCANLINE: "扫描线测试",
}

const TAB_HOTKEYS: Dictionary = {
	TabMode.MONSTER: "Ctrl+1",
	TabMode.FX: "Ctrl+2",
	TabMode.SOUL: "Ctrl+3",
	TabMode.VESSEL: "Ctrl+4",
	TabMode.SCANLINE: "Ctrl+5",
}

var _data := StudioData.new()
var _stage := StudioStage.new()
var _sandbox := StudioSandbox.new()
var _table_win: StudioTable

var _active_tab: TabMode = TabMode.MONSTER
var _tab_buttons: Dictionary = {}
var _tab_dirty: Dictionary = {}
var _stage_panels_hidden: bool = false

var _monster_panel: MonsterPanelScript
var _fx_panel: FxPanelScript
var _scanline_panel: ScanlinePanelScript
var _soul_overlay: PanelContainer
var _soul_view: Control
var _vessel_overlay: PanelContainer
var _vessel_view: Control

var _stage_toolbar: PanelContainer
var _map_opt: OptionButton
var _weather_btn: Button
var _grass_btn: Button
var _post_pixel_btn: Button
var _guides_btn: Button
var _nine_rings_btn: Button
var _dummy_btn: Button
var _trial_btn: Button
var _panels_toggle_btn: Button

var _trial_chip: PanelContainer
var _trial_chip_label: Label
var _quick_save_btn: Button
var _toast_host: WorkbenchToastHost
var _palette: WorkbenchCommandPalette


func _ready() -> void:
	_stage.setup(self)
	_data.reload_all()
	_build_top_bar()
	_build_stage_toolbar()

	_setup_monster_panel()

	_setup_fx_panel()

	_scanline_panel = ScanlinePanelScript.new()
	add_child(_scanline_panel)
	_scanline_panel.setup()
	_scanline_panel.status_changed.connect(_set_status)

	_setup_studio_overlays()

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

	_toast_host = ToastHostScript.new()
	add_child(_toast_host)

	_palette = PaletteScript.new()
	add_child(_palette)
	_palette.setup(_collect_palette_items)

	_populate_maps()
	if not _data.maps.is_empty():
		_select_map(0)
	_update_weather_btn()
	_switch_tab(TabMode.MONSTER)


func _process(delta: float) -> void:
	if _sandbox.is_active():
		_sandbox.step(delta, _stage.get_time_scale(), _stage.get_view_height())
		_stage.refresh_nine_rings_overlay()
		if _trial_chip_label != null:
			_trial_chip_label.text = _sandbox.get_summary()
		return
	if _active_tab == TabMode.MONSTER:
		_stage.step(delta)
		_monster_panel.step_ui()
	elif _active_tab == TabMode.FX:
		_stage.step(delta)
		_fx_panel.step(delta)
	elif _active_tab == TabMode.SCANLINE:
		_scanline_panel.step(delta)


func _exit_tree() -> void:
	_sandbox.stop()


func _unhandled_input(event: InputEvent) -> void:
	if _palette != null and _palette.visible:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if _consume_shortcut(event):
			return

	if _is_3d_tab(_active_tab):
		_stage.handle_viewport_input(event)


func _consume_shortcut(event: InputEventKey) -> bool:
	if (event.ctrl_pressed or event.meta_pressed) and _handle_modified_key(event):
		get_viewport().set_input_as_handled()
		return true
	if _handle_stage_shortcut(event):
		get_viewport().set_input_as_handled()
		return true
	return _is_text_input_focused()


func _setup_monster_panel() -> void:
	_monster_panel = MonsterPanelScript.new()
	add_child(_monster_panel)
	_monster_panel.setup(_data, _stage)
	_monster_panel.status_changed.connect(_set_status)
	_monster_panel.action_toast_requested.connect(_push_action_toast)
	_monster_panel.dirty_changed.connect(func(is_dirty: bool) -> void:
		_set_tab_dirty(TabMode.MONSTER, is_dirty)
	)
	_monster_panel.open_soul_requested.connect(_jump_to_soul)
	_monster_panel.open_vessel_requested.connect(_jump_to_vessel)
	_monster_panel.subject_changed.connect(func(lbl: String) -> void:
		if _fx_panel != null:
			_fx_panel.set_target_subject_label(lbl)
	)
	_monster_panel.trial_stop_requested.connect(func() -> void:
		if _sandbox.is_active():
			_stop_trial()
	)


func _setup_fx_panel() -> void:
	_fx_panel = FxPanelScript.new()
	add_child(_fx_panel)
	_fx_panel.setup(_stage)
	_fx_panel.status_changed.connect(_set_status)
	_fx_panel.action_toast_requested.connect(_push_action_toast)
	_fx_panel.dirty_changed.connect(func(is_dirty: bool) -> void:
		_set_tab_dirty(TabMode.FX, is_dirty)
	)
	_fx_panel.set_target_subject_label(_monster_panel.current_subject_label())
	_fx_panel.cycle_target_requested.connect(func() -> void:
		var next_lbl := _monster_panel.cycle_monster_subject()
		_fx_panel.set_target_subject_label(next_lbl)
		_set_status("已切换受击靶子：%s" % next_lbl, false)
	)
	_fx_panel.open_monster_tab_requested.connect(func() -> void:
		_switch_tab(TabMode.MONSTER)
		_set_stage_panels_hidden(false, false)
	)


func _setup_studio_overlays() -> void:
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
	if _vessel_view.has_signal("status_changed"):
		_vessel_view.connect("status_changed", _set_status)
	if _vessel_view.has_signal("action_toast_requested"):
		_vessel_view.connect("action_toast_requested", _push_action_toast)
	if _vessel_view.has_signal("dirty_changed"):
		_vessel_view.connect("dirty_changed", func(is_dirty: bool) -> void:
			_set_tab_dirty(TabMode.VESSEL, is_dirty)
		)
	if _vessel_view.has_signal("preview_in_scanline_requested"):
		_vessel_view.connect("preview_in_scanline_requested", _jump_to_scanline_vessel)


func _handle_stage_shortcut(ke: InputEventKey) -> bool:
	if _is_text_input_focused():
		return false
	if ke.keycode == KEY_H and _is_3d_tab(_active_tab):
		_toggle_stage_panels()
		return true
	if _active_tab == TabMode.FX and _fx_panel.handle_shortcut(ke):
		return true
	if ke.keycode == KEY_SPACE and _is_3d_tab(_active_tab):
		_stage.trigger_single_attack()
		return true
	return false


func _handle_modified_key(ke: InputEventKey) -> bool:
	match ke.keycode:
		KEY_K:
			_palette.toggle()
		KEY_S:
			_save_active_tab()
		KEY_Z, KEY_Y:
			if _is_text_input_focused():
				return false
			if ke.keycode == KEY_Y or ke.shift_pressed:
				_redo_active_tab()
			else:
				_undo_active_tab()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			_switch_tab((ke.keycode - KEY_1) as TabMode)
		_:
			return false
	return true


func _is_3d_tab(mode: TabMode) -> bool:
	return mode == TabMode.MONSTER or mode == TabMode.FX


func _is_text_input_focused() -> bool:
	var focus_ctrl := get_viewport().gui_get_focus_owner()
	return focus_ctrl is LineEdit or focus_ctrl is TextEdit or focus_ctrl is CodeEdit


func _build_full_overlay() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 10
	panel.offset_right = -10
	panel.offset_top = 58
	panel.offset_bottom = -10
	panel.add_theme_stylebox_override("panel", ThemeLib.make_panel_style())
	panel.visible = false
	add_child(panel)
	return panel


func _build_top_bar() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", ThemeLib.make_panel_style(0.92, 6, 10, 5))
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 10
	panel.offset_right = -10
	panel.offset_top = 8
	panel.offset_bottom = 50
	add_child(panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	panel.add_child(hbox)

	var title := Label.new()
	title.text = "Workbench"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", ThemeLib.TITLE_COLOR)
	hbox.add_child(title)

	hbox.add_child(VSeparator.new())

	for mode in [TabMode.MONSTER, TabMode.FX]:
		_add_tab_button(hbox, mode)

	hbox.add_child(VSeparator.new())

	for mode in [TabMode.SOUL, TabMode.VESSEL, TabMode.SCANLINE]:
		_add_tab_button(hbox, mode)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	_trial_chip = PanelContainer.new()
	_trial_chip.add_theme_stylebox_override(
			"panel",
			ThemeLib.make_badge_style(ThemeLib.ACTIVE_TAB_BG, ThemeLib.ACTIVE_TAB_COLOR)
	)
	_trial_chip.visible = false
	hbox.add_child(_trial_chip)

	_trial_chip_label = Label.new()
	_trial_chip_label.add_theme_font_size_override("font_size", 12)
	_trial_chip_label.add_theme_color_override("font_color", ThemeLib.ACTIVE_TAB_COLOR)
	_trial_chip.add_child(_trial_chip_label)

	var palette_btn := Button.new()
	palette_btn.text = "跳转 / 指令   Ctrl+K"
	palette_btn.focus_mode = Control.FOCUS_NONE
	palette_btn.tooltip_text = "快速搜索页面、怪物、魂灵、魂器、特效 Cue 或快捷动作 (Ctrl+K)"
	ThemeLib.apply_chip_button_style(palette_btn)
	palette_btn.pressed.connect(func() -> void: _palette.open())
	hbox.add_child(palette_btn)

	_quick_save_btn = Button.new()
	_quick_save_btn.text = "保存  Ctrl+S"
	_quick_save_btn.focus_mode = Control.FOCUS_NONE
	_quick_save_btn.tooltip_text = "保存当前模块的修改 (Ctrl+S)"
	ThemeLib.apply_chip_button_style(_quick_save_btn, ThemeLib.OK_COLOR)
	_quick_save_btn.pressed.connect(_save_active_tab)
	hbox.add_child(_quick_save_btn)


func _add_tab_button(parent: HBoxContainer, mode: TabMode) -> void:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.text = String(TAB_TITLES[mode])
	btn.tooltip_text = "%s (%s)" % [String(TAB_TITLES[mode]), String(TAB_HOTKEYS[mode])]
	btn.pressed.connect(func() -> void: _switch_tab(mode))
	parent.add_child(btn)
	_tab_buttons[mode] = btn
	_tab_dirty[mode] = false


func _build_stage_toolbar() -> void:
	_stage_toolbar = PanelContainer.new()
	_stage_toolbar.add_theme_stylebox_override("panel", ThemeLib.make_capsule_style())
	_stage_toolbar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_stage_toolbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_stage_toolbar.offset_top = 56
	_stage_toolbar.offset_bottom = 92
	_stage_toolbar.z_index = 20
	add_child(_stage_toolbar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 5)
	_stage_toolbar.add_child(hbox)

	_map_opt = OptionButton.new()
	_map_opt.custom_minimum_size = Vector2(96, 0)
	_map_opt.focus_mode = Control.FOCUS_NONE
	_map_opt.tooltip_text = "切换 3D 舞台地图"
	_map_opt.item_selected.connect(_select_map)
	hbox.add_child(_map_opt)

	_weather_btn = _make_stage_btn("天气", false, "循环切换舞台天气效果")
	_weather_btn.pressed.connect(func() -> void:
		_stage.cycle_weather()
		_update_weather_btn()
	)
	hbox.add_child(_weather_btn)

	var closeup_btn := _make_stage_btn("特写", false, "拉近镜头查看模型细节 (H=6.0)")
	closeup_btn.pressed.connect(func() -> void: _stage.set_view_height(6.0))
	hbox.add_child(closeup_btn)

	var battle_view_btn := _make_stage_btn("战场", false, "恢复默认实战俯视视角")
	battle_view_btn.pressed.connect(func() -> void: _stage.reset_to_battle_view())
	hbox.add_child(battle_view_btn)

	hbox.add_child(VSeparator.new())

	_add_stage_toggles(hbox)

	hbox.add_child(VSeparator.new())

	_trial_btn = _make_stage_btn("▶ 试跑", false, "用当前怪物开启实时战斗沙盒")
	_trial_btn.pressed.connect(_on_toggle_trial)
	hbox.add_child(_trial_btn)

	var table_btn := _make_stage_btn("总表", false, "打开全部怪物与魂灵反查总表")
	table_btn.pressed.connect(func() -> void:
		if _table_win != null:
			_table_win.open_table()
	)
	hbox.add_child(table_btn)

	_panels_toggle_btn = _make_stage_btn("净屏 H", true, "隐藏/显示左右侧栏，纯粹审视 3D 舞台 (H)")
	_panels_toggle_btn.toggled.connect(func(on: bool) -> void:
		_set_stage_panels_hidden(on, false)
	)
	hbox.add_child(_panels_toggle_btn)


func _add_stage_toggles(hbox: HBoxContainer) -> void:
	_grass_btn = _make_stage_btn("草地", true, "显示/隐藏地表草地")
	_grass_btn.button_pressed = true
	_grass_btn.toggled.connect(func(on: bool) -> void: _stage.set_grass_visible(on))
	hbox.add_child(_grass_btn)

	_post_pixel_btn = _make_stage_btn(
			"像素后处理",
			true,
			"开启/关闭主屏幕 2D 后处理（色调映射/暗角/抖动/颗粒）与像素化低分输出；关闭后以原生分辨率直出 3D 画面"
	)
	_post_pixel_btn.button_pressed = _stage.is_post_pixel_enabled()
	_post_pixel_btn.toggled.connect(func(on: bool) -> void:
		_stage.set_post_pixel_enabled(on)
		_set_status(
				"已开启主屏幕 2D 后处理与像素化输出" if on else "已关闭主屏幕 2D 后处理与像素化输出（原生分辨率直出）",
				false
		)
	)
	hbox.add_child(_post_pixel_btn)

	_guides_btn = _make_stage_btn(
			"辅助线",
			true,
			"红/绿环=碰撞半径 · 蓝环=交战范围 · 黄十字=受击高度 · 品红菱形=模型顶高"
	)
	_guides_btn.button_pressed = false
	_guides_btn.toggled.connect(func(on: bool) -> void: _stage.set_guides_visible(on))
	hbox.add_child(_guides_btn)

	_nine_rings_btn = _make_stage_btn(
			"九环",
			true,
			"显示/隐藏九环范围参考线（青=近 / 黄=中 / 橙=远）"
	)
	_nine_rings_btn.button_pressed = false
	_nine_rings_btn.toggled.connect(func(on: bool) -> void: _stage.set_nine_rings_visible(on))
	hbox.add_child(_nine_rings_btn)

	_dummy_btn = _make_stage_btn("木桩", true, "显示/隐藏攻击目标木桩")
	_dummy_btn.button_pressed = true
	_dummy_btn.toggled.connect(func(on: bool) -> void: _stage.set_dummy_visible(on))
	hbox.add_child(_dummy_btn)


func _make_stage_btn(label: String, toggle: bool, tip: String) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.toggle_mode = toggle
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = tip
	ThemeLib.apply_chip_button_style(btn)
	return btn


func _switch_tab(mode: TabMode) -> void:
	var prev_tab := _active_tab
	if _sandbox.is_active() and mode != TabMode.MONSTER:
		_stop_trial()
	_active_tab = mode

	for m in _tab_buttons.keys():
		_refresh_tab_button(m as TabMode)

	var is_3d := _is_3d_tab(mode)
	_stage_toolbar.visible = is_3d
	_monster_panel.visible = (mode == TabMode.MONSTER)
	_fx_panel.visible = (mode == TabMode.FX)
	_monster_panel.set_side_panels_visible(not _stage_panels_hidden)
	_fx_panel.set_side_panels_visible(not _stage_panels_hidden)
	_soul_overlay.visible = (mode == TabMode.SOUL)
	_vessel_overlay.visible = (mode == TabMode.VESSEL)
	_scanline_panel.visible = (mode == TabMode.SCANLINE)
	_refresh_quick_save_btn()

	if prev_tab == TabMode.SOUL or prev_tab == TabMode.VESSEL:
		if mode == TabMode.MONSTER:
			_data.reload_all()
			_monster_panel.reload_subjects()
	elif mode == TabMode.MONSTER:
		_monster_panel.refresh_soul_dropdown()

	_refresh_selected_tab(mode)


func _refresh_selected_tab(mode: TabMode) -> void:
	if mode == TabMode.SOUL and _soul_view.has_method("on_tab_shown"):
		_soul_view.call("on_tab_shown")
	elif mode == TabMode.VESSEL and _vessel_view.has_method("on_tab_shown"):
		_vessel_view.call("on_tab_shown")
	elif mode == TabMode.SCANLINE:
		_scanline_panel.reload_data()


func _refresh_tab_button(mode: TabMode) -> void:
	if not _tab_buttons.has(mode):
		return
	var btn := _tab_buttons[mode] as Button
	var is_dirty := bool(_tab_dirty.get(mode, false))
	var base_title := String(TAB_TITLES[mode])
	btn.text = "%s •" % base_title if is_dirty else base_title
	ThemeLib.apply_tab_button_style(btn, mode == _active_tab)


func _set_tab_dirty(mode: TabMode, is_dirty: bool) -> void:
	_tab_dirty[mode] = is_dirty
	_refresh_tab_button(mode)
	if mode == _active_tab:
		_refresh_quick_save_btn()


func _refresh_quick_save_btn() -> void:
	if _quick_save_btn == null:
		return
	var can_save := _active_tab in [TabMode.MONSTER, TabMode.FX, TabMode.VESSEL]
	_quick_save_btn.visible = can_save
	var is_dirty := bool(_tab_dirty.get(_active_tab, false))
	_quick_save_btn.text = "保存 *  Ctrl+S" if is_dirty else "保存  Ctrl+S"
	ThemeLib.apply_chip_button_style(
			_quick_save_btn,
			ThemeLib.WARN_COLOR if is_dirty else ThemeLib.OK_COLOR
	)
	if is_dirty:
		_quick_save_btn.add_theme_color_override("font_color", ThemeLib.WARN_COLOR)


func _save_active_tab() -> void:
	match _active_tab:
		TabMode.MONSTER:
			_monster_panel.save_current()
		TabMode.FX:
			_fx_panel.save_current()
		TabMode.VESSEL:
			if _vessel_view.has_method("save_current"):
				_vessel_view.call("save_current")
		TabMode.SOUL:
			_set_status("魂灵库为只读参考，请使用草稿区「复制给 AI」", false)
		TabMode.SCANLINE:
			_set_status("扫描线参数请使用右侧「复制扫光参数摘要」", false)


func _toggle_stage_panels() -> void:
	_set_stage_panels_hidden(not _stage_panels_hidden, true)


func _set_stage_panels_hidden(is_hidden: bool, announce: bool) -> void:
	_stage_panels_hidden = is_hidden
	if _panels_toggle_btn != null and _panels_toggle_btn.button_pressed != is_hidden:
		_panels_toggle_btn.set_pressed_no_signal(is_hidden)
	_monster_panel.set_side_panels_visible(not is_hidden)
	_fx_panel.set_side_panels_visible(not is_hidden)
	if announce:
		_set_status("已隐藏侧栏（按 H 恢复）" if is_hidden else "已恢复侧栏", false)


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
	if _toast_host != null:
		_toast_host.push(msg, "warn" if is_warn else "ok")


func _push_action_toast(
		msg: String,
		kind: String,
		action_label: String,
		action_cb: Callable,
		duration: float = 4.2
) -> void:
	if _toast_host != null:
		_toast_host.push(msg, kind, duration, action_label, action_cb)


func _undo_active_tab() -> void:
	match _active_tab:
		TabMode.MONSTER:
			_monster_panel.undo_last()
		TabMode.FX:
			_fx_panel.undo_last()
		_:
			_set_status("当前页面暂无可撤销项", true)


func _redo_active_tab() -> void:
	match _active_tab:
		TabMode.MONSTER:
			_monster_panel.redo_last()
		TabMode.FX:
			_fx_panel.redo_last()
		_:
			_set_status("当前页面暂无可重做项", true)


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
	_trial_btn.text = "■ 停止"
	_trial_btn.add_theme_color_override("font_color", ThemeLib.WARN_COLOR)
	_trial_chip.visible = true
	_set_status("已进入实战试跑模式", false)


func _stop_trial() -> void:
	_sandbox.stop()
	_stage.set_preview_visible(true)
	_trial_btn.text = "▶ 试跑"
	ThemeLib.apply_chip_button_style(_trial_btn)
	_trial_chip.visible = false
	_set_status("已切回静态标定模式", false)


func _collect_palette_items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []

	for mode in [
			TabMode.MONSTER,
			TabMode.FX,
			TabMode.SOUL,
			TabMode.VESSEL,
			TabMode.SCANLINE,
	]:
		var target_mode: TabMode = mode
		items.append({
			"category": "页面",
			"title": String(TAB_TITLES[target_mode]),
			"hint": String(TAB_HOTKEYS[target_mode]),
			"keywords": "tab page 切换 %s" % String(TAB_TITLES[target_mode]),
			"priority": 30,
			"action": func() -> void: _switch_tab(target_mode),
		})

	_add_edit_commands(items)
	_add_stage_commands(items)

	_add_monster_and_fx_commands(items)

	_add_studio_commands(items)

	return items


func _add_edit_commands(items: Array[Dictionary]) -> void:
	items.append({
		"category": "动作",
		"title": "保存当前模块",
		"hint": "Ctrl+S",
		"keywords": "save 保存 tres",
		"priority": 28,
		"action": _save_active_tab,
	})
	items.append({
		"category": "动作",
		"title": "撤销上一步修改",
		"hint": "Ctrl+Z",
		"keywords": "undo 撤销 退回",
		"priority": 27,
		"action": _undo_active_tab,
	})
	items.append({
		"category": "动作",
		"title": "重做已撤销修改",
		"hint": "Ctrl+Y",
		"keywords": "redo 重做 恢复",
		"priority": 26,
		"action": _redo_active_tab,
	})


func _add_stage_commands(items: Array[Dictionary]) -> void:
	_add_view_commands(items)
	items.append({
		"category": "动作",
		"title": "打开怪物与魂灵总表",
		"hint": "Table",
		"keywords": "table 总表 怪物 魂灵",
		"priority": 22,
		"action": func() -> void:
			if _table_win != null:
				_table_win.open_table(),
	})
	items.append({
		"category": "动作",
		"title": "切换九环范围参考线",
		"hint": "3D 舞台",
		"keywords": "rings nine 九环 范围",
		"priority": 20,
		"action": func() -> void:
			if not _is_3d_tab(_active_tab):
				_switch_tab(TabMode.MONSTER)
			_nine_rings_btn.button_pressed = not _nine_rings_btn.button_pressed,
	})
	items.append({
		"category": "动作",
		"title": "开始 / 停止实战试跑",
		"hint": "Sandbox",
		"keywords": "trial sandbox 试跑 战斗",
		"priority": 20,
		"action": func() -> void:
			if _active_tab != TabMode.MONSTER:
				_switch_tab(TabMode.MONSTER)
			_on_toggle_trial(),
	})


func _add_view_commands(items: Array[Dictionary]) -> void:
	items.append({
		"category": "动作",
		"title": "隐藏 / 显示 3D 侧栏（净屏模式）",
		"hint": "H",
		"keywords": "hide panels focus 净屏 隐藏",
		"priority": 25,
		"action": func() -> void:
			if not _is_3d_tab(_active_tab):
				_switch_tab(TabMode.MONSTER)
			_toggle_stage_panels(),
	})
	items.append({
		"category": "动作",
		"title": "循环切换舞台天气",
		"hint": "3D 舞台",
		"keywords": "weather rain sunny 天气 下雨 晴天",
		"priority": 24,
		"action": func() -> void:
			if not _is_3d_tab(_active_tab):
				_switch_tab(TabMode.MONSTER)
			_stage.cycle_weather()
			_update_weather_btn(),
	})
	items.append({
		"category": "动作",
		"title": "切换主屏幕 2D 后处理与像素化输出",
		"hint": "3D 舞台",
		"keywords": "post process pixel 2d 后处理 像素 像素化 原生 分辨率",
		"priority": 23,
		"action": func() -> void:
			if not _is_3d_tab(_active_tab):
				_switch_tab(TabMode.MONSTER)
			_post_pixel_btn.button_pressed = not _post_pixel_btn.button_pressed,
	})


func _add_monster_and_fx_commands(items: Array[Dictionary]) -> void:
	for entry in _monster_panel.get_palette_entries():
		var idx := int(entry["subject_idx"])
		items.append({
			"category": String(entry["category"]),
			"title": String(entry["title"]),
			"hint": String(entry["hint"]),
			"keywords": String(entry["keywords"]),
			"priority": 14,
			"action": func() -> void:
				_switch_tab(TabMode.MONSTER)
				_set_stage_panels_hidden(false, false)
				_monster_panel.select_subject(idx),
		})

	for entry in _fx_panel.get_palette_entries():
		var tag := String(entry["tag"])
		items.append({
			"category": "特效",
			"title": String(entry["title"]),
			"hint": tag,
			"keywords": String(entry["keywords"]),
			"priority": 12,
			"action": func() -> void:
				_switch_tab(TabMode.FX)
				_set_stage_panels_hidden(false, false)
				_fx_panel.trigger_cue_by_tag(tag),
		})


func _add_studio_commands(items: Array[Dictionary]) -> void:
	if _soul_view.has_method("get_palette_entries"):
		var soul_entries: Variant = _soul_view.call("get_palette_entries")
		if soul_entries is Array:
			for raw in soul_entries:
				if raw is Dictionary:
					var folder := String(raw["folder"])
					items.append({
						"category": "魂灵",
						"title": String(raw["title"]),
						"hint": folder,
						"keywords": String(raw["keywords"]),
						"priority": 10,
						"action": func() -> void:
							_switch_tab(TabMode.SOUL)
							_soul_view.call("select_soul_by_folder", folder),
					})

	if _vessel_view.has_method("get_palette_entries"):
		var vessel_entries: Variant = _vessel_view.call("get_palette_entries")
		if vessel_entries is Array:
			for raw in vessel_entries:
				if raw is Dictionary:
					var folder := String(raw["folder"])
					items.append({
						"category": "魂器",
						"title": String(raw["title"]),
						"hint": folder,
						"keywords": String(raw["keywords"]),
						"priority": 10,
						"action": func() -> void:
							_switch_tab(TabMode.VESSEL)
							_vessel_view.call("select_vessel_by_folder", folder),
					})


func _jump_to_soul(soul_id: String) -> void:
	_switch_tab(TabMode.SOUL)
	if _soul_view != null and _soul_view.has_method("select_soul_by_folder"):
		_soul_view.call("select_soul_by_folder", soul_id)
	_set_status("已跳转到魂灵：%s" % soul_id, false)


func _jump_to_vessel(vessel_id: String) -> void:
	_switch_tab(TabMode.VESSEL)
	if _vessel_view != null and _vessel_view.has_method("select_vessel_by_folder"):
		_vessel_view.call("select_vessel_by_folder", vessel_id)
	_set_status("已跳转到魂器：%s" % vessel_id, false)


func _jump_to_scanline_vessel(folder: String) -> void:
	_switch_tab(TabMode.SCANLINE)
	if _scanline_panel != null:
		_scanline_panel.select_vessel_by_folder(folder)
	_set_status("已在扫描线测试中载入魂器：%s" % folder, false)
