class_name GameWorkbench
extends Control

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

var _toolbar := WorkbenchToolbar.new()
var _commands := WorkbenchCommands.new()
var _data := StudioData.new()
var _stage := StudioStage.new()
var _sandbox := StudioSandbox.new()
var _table_win: StudioTable

var _active_tab: WorkbenchCommands.TabMode = WorkbenchCommands.TabMode.MONSTER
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


var _trial_chip: PanelContainer
var _trial_chip_label: Label
var _quick_save_btn: Button
var _toast_host: WorkbenchToastHost
var _palette: WorkbenchCommandPalette


func _ready() -> void:
	_stage.setup(self)
	_data.reload_all()
	_build_top_bar()
	_toolbar.map_selected.connect(_select_map)
	_toolbar.weather_changed.connect(_update_weather_btn)
	_toolbar.status_changed.connect(_set_status)
	_toolbar.trial_requested.connect(_on_toggle_trial)
	_toolbar.panels_changed.connect(_set_stage_panels_hidden)
	_toolbar.build_stage_toolbar(self, _stage)

	_setup_monster_panel()

	_setup_fx_panel()

	_scanline_panel = ScanlinePanelScript.new()
	add_child(_scanline_panel)
	_scanline_panel.setup()
	_scanline_panel.status_changed.connect(_set_status)

	_setup_studio_overlays()

	_table_win = StudioTable.new()
	_toolbar.table = _table_win
	add_child(_table_win)
	_table_win.setup(_data)
	_table_win.edit_monster_requested.connect(func(idx: int) -> void:
		_switch_tab(WorkbenchCommands.TabMode.MONSTER)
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
	_bind_commands()
	_palette.setup(_commands.collect_palette_items)

	_populate_maps()
	if not _data.maps.is_empty():
		_select_map(0)
	_update_weather_btn()
	_switch_tab(WorkbenchCommands.TabMode.MONSTER)


func _process(delta: float) -> void:
	if _sandbox.is_active():
		_sandbox.step(delta, _stage.get_time_scale(), _stage.get_view_height())
		_stage.refresh_nine_rings_overlay()
		if _trial_chip_label != null:
			_trial_chip_label.text = _sandbox.get_summary()
		return
	if _active_tab == WorkbenchCommands.TabMode.MONSTER:
		_stage.step(delta)
		_monster_panel.step_ui()
	elif _active_tab == WorkbenchCommands.TabMode.FX:
		_stage.step(delta)
	elif _active_tab == WorkbenchCommands.TabMode.SCANLINE:
		_scanline_panel.step(delta)


func _exit_tree() -> void:
	_sandbox.stop()


func _gui_input(event: InputEvent) -> void:
	if (_palette != null and _palette.visible) or not _is_3d_tab(_active_tab) or _sandbox.is_active():
		if _stage.is_dragging():
			_stage.cancel_drag()
			mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	var handled := _stage.handle_viewport_input(event)
	mouse_default_cursor_shape = Control.CURSOR_DRAG if _stage.is_dragging() else Control.CURSOR_ARROW
	if handled:
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if _palette != null and _palette.visible:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if _consume_shortcut(event):
			return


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
		_set_tab_dirty(WorkbenchCommands.TabMode.MONSTER, is_dirty)
	)
	_monster_panel.open_soul_requested.connect(_jump_to_soul)
	_monster_panel.open_vessel_requested.connect(_jump_to_vessel)
	_monster_panel.trial_stop_requested.connect(func() -> void:
		if _sandbox.is_active():
			_stop_trial()
	)


func _setup_fx_panel() -> void:
	_fx_panel = FxPanelScript.new()
	add_child(_fx_panel)
	_fx_panel.setup(_data, _stage)
	_fx_panel.status_changed.connect(_set_status)
	_fx_panel.action_toast_requested.connect(_push_action_toast)
	_fx_panel.dirty_changed.connect(func(is_dirty: bool) -> void:
		_set_tab_dirty(WorkbenchCommands.TabMode.FX, is_dirty)
	)
	_fx_panel.open_player_requested.connect(func(character_id: StringName) -> void:
		_switch_tab(WorkbenchCommands.TabMode.MONSTER)
		_monster_panel.select_player_by_id(character_id)
		_set_stage_panels_hidden(false, false)
	)
	_fx_panel.open_vessel_requested.connect(_jump_to_vessel)
	_fx_panel.open_monster_requested.connect(func(monster_idx: int) -> void:
		_switch_tab(WorkbenchCommands.TabMode.MONSTER)
		_monster_panel.select_monster_by_index(monster_idx)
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
			_set_tab_dirty(WorkbenchCommands.TabMode.VESSEL, is_dirty)
		)
	if _vessel_view.has_signal("preview_in_scanline_requested"):
		_vessel_view.connect("preview_in_scanline_requested", _jump_to_scanline_vessel)


func _handle_stage_shortcut(ke: InputEventKey) -> bool:
	if _is_text_input_focused():
		return false
	if ke.keycode == KEY_H and _is_3d_tab(_active_tab):
		_toggle_stage_panels()
		return true
	if _active_tab == WorkbenchCommands.TabMode.FX and _fx_panel.handle_shortcut(ke):
		return true
	if ke.keycode == KEY_SPACE and _active_tab == WorkbenchCommands.TabMode.MONSTER:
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
			_switch_tab((ke.keycode - KEY_1) as WorkbenchCommands.TabMode)
		_:
			return false
	return true


func _is_3d_tab(mode: WorkbenchCommands.TabMode) -> bool:
	return mode == WorkbenchCommands.TabMode.MONSTER or mode == WorkbenchCommands.TabMode.FX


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

	for mode in [
			WorkbenchCommands.TabMode.MONSTER,
			WorkbenchCommands.TabMode.FX
	]:
		_add_tab_button(hbox, mode)

	hbox.add_child(VSeparator.new())

	for mode in [
			WorkbenchCommands.TabMode.SOUL,
			WorkbenchCommands.TabMode.VESSEL,
			WorkbenchCommands.TabMode.SCANLINE
	]:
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


func _add_tab_button(parent: HBoxContainer, mode: WorkbenchCommands.TabMode) -> void:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.text = String(WorkbenchCommands.TAB_TITLES[mode])
	btn.tooltip_text = "%s (%s)" % [btn.text, String(WorkbenchCommands.TAB_HOTKEYS[mode])]
	btn.pressed.connect(func() -> void: _switch_tab(mode))
	parent.add_child(btn)
	_tab_buttons[mode] = btn
	_tab_dirty[mode] = false


func _switch_tab(mode: WorkbenchCommands.TabMode) -> void:
	_stage.cancel_drag()
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	var prev_tab := _active_tab
	if _sandbox.is_active() and mode != WorkbenchCommands.TabMode.MONSTER:
		_stop_trial()
	_active_tab = mode
	_commands.active_tab = mode

	for m in _tab_buttons.keys():
		_refresh_tab_button(m as WorkbenchCommands.TabMode)

	var is_3d := _is_3d_tab(mode)
	_toolbar.stage_toolbar.visible = is_3d
	_monster_panel.visible = (mode == WorkbenchCommands.TabMode.MONSTER)
	_fx_panel.visible = (mode == WorkbenchCommands.TabMode.FX)
	_monster_panel.set_side_panels_visible(not _stage_panels_hidden)
	_fx_panel.set_side_panels_visible(not _stage_panels_hidden)
	_soul_overlay.visible = (mode == WorkbenchCommands.TabMode.SOUL)
	_vessel_overlay.visible = (mode == WorkbenchCommands.TabMode.VESSEL)
	_scanline_panel.visible = (mode == WorkbenchCommands.TabMode.SCANLINE)
	_refresh_quick_save_btn()

	if prev_tab == WorkbenchCommands.TabMode.SOUL or prev_tab == WorkbenchCommands.TabMode.VESSEL:
		if mode == WorkbenchCommands.TabMode.MONSTER:
			_data.reload_all()
			_monster_panel.reload_subjects()
			_stage.set_dummy_monster(null)
		elif mode == WorkbenchCommands.TabMode.FX:
			_data.reload_all()
	elif mode == WorkbenchCommands.TabMode.MONSTER:
		_monster_panel.refresh_soul_dropdown()
		_stage.set_dummy_monster(null)
		_monster_panel.sync_stage_to_current()

	_refresh_selected_tab(mode)


func _refresh_selected_tab(mode: WorkbenchCommands.TabMode) -> void:
	if mode == WorkbenchCommands.TabMode.FX:
		_fx_panel.on_tab_shown(_monster_panel.current_player_id())
		if _toolbar.dummy_btn != null:
			_toolbar.dummy_btn.set_pressed_no_signal(true)
	elif mode == WorkbenchCommands.TabMode.SOUL and _soul_view.has_method("on_tab_shown"):
		_soul_view.call("on_tab_shown")
	elif mode == WorkbenchCommands.TabMode.VESSEL and _vessel_view.has_method("on_tab_shown"):
		_vessel_view.call("on_tab_shown")
	elif mode == WorkbenchCommands.TabMode.SCANLINE:
		_scanline_panel.reload_data()


func _refresh_tab_button(mode: WorkbenchCommands.TabMode) -> void:
	if not _tab_buttons.has(mode):
		return
	var btn := _tab_buttons[mode] as Button
	var is_dirty := bool(_tab_dirty.get(mode, false))
	var base_title := String(WorkbenchCommands.TAB_TITLES[mode])
	btn.text = "%s •" % base_title if is_dirty else base_title
	ThemeLib.apply_tab_button_style(btn, mode == _active_tab)


func _set_tab_dirty(mode: WorkbenchCommands.TabMode, is_dirty: bool) -> void:
	_tab_dirty[mode] = is_dirty
	_refresh_tab_button(mode)
	if mode == _active_tab:
		_refresh_quick_save_btn()


func _refresh_quick_save_btn() -> void:
	if _quick_save_btn == null:
		return
	var can_save := _active_tab in [
			WorkbenchCommands.TabMode.MONSTER,
			WorkbenchCommands.TabMode.FX,
			WorkbenchCommands.TabMode.VESSEL
	]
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
		WorkbenchCommands.TabMode.MONSTER:
			_monster_panel.save_current()
		WorkbenchCommands.TabMode.FX:
			_fx_panel.save_current()
		WorkbenchCommands.TabMode.VESSEL:
			if _vessel_view.has_method("save_current"):
				_vessel_view.call("save_current")
		WorkbenchCommands.TabMode.SOUL:
			_set_status("魂灵库为只读参考，请使用草稿区「复制给 AI」", false)
		WorkbenchCommands.TabMode.SCANLINE:
			_set_status("扫描线参数请使用右侧「复制扫光参数摘要」", false)


func _toggle_stage_panels() -> void:
	_set_stage_panels_hidden(not _stage_panels_hidden, true)


func _set_stage_panels_hidden(is_hidden: bool, announce: bool) -> void:
	_stage_panels_hidden = is_hidden
	if _toolbar.panels_toggle_btn != null and _toolbar.panels_toggle_btn.button_pressed != is_hidden:
		_toolbar.panels_toggle_btn.set_pressed_no_signal(is_hidden)
	_monster_panel.set_side_panels_visible(not is_hidden)
	_fx_panel.set_side_panels_visible(not is_hidden)
	if announce:
		_set_status("已隐藏侧栏（按 H 恢复）" if is_hidden else "已恢复侧栏", false)


func _populate_maps() -> void:
	_toolbar.map_opt.clear()
	for m in _data.maps:
		_toolbar.map_opt.add_item(String(m.get("label", "Map")))


func _select_map(idx: int) -> void:
	if idx < 0 or idx >= _data.maps.size():
		return
	var map_res := _data.maps[idx].get("resource") as MapData
	_stage.load_map(map_res)
	_update_weather_btn()


func _update_weather_btn() -> void:
	if _toolbar.weather_btn != null:
		var lbl := _stage.get_weather_label()
		_toolbar.weather_btn.text = "天气:%s" % lbl if not lbl.is_empty() else "天气"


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
		WorkbenchCommands.TabMode.MONSTER:
			_monster_panel.undo_last()
		WorkbenchCommands.TabMode.FX:
			_fx_panel.undo_last()
		_:
			_set_status("当前页面暂无可撤销项", true)


func _redo_active_tab() -> void:
	match _active_tab:
		WorkbenchCommands.TabMode.MONSTER:
			_monster_panel.redo_last()
		WorkbenchCommands.TabMode.FX:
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
	_stage.cancel_drag()
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	_stage.set_preview_visible(false)
	_stage.reset_to_battle_view()
	_sandbox.start(self, _stage.get_view(), m, 1)
	_toolbar.trial_btn.text = "■ 停止"
	_toolbar.trial_btn.add_theme_color_override("font_color", ThemeLib.WARN_COLOR)
	_trial_chip.visible = true
	_set_status("已进入实战试跑模式", false)


func _stop_trial() -> void:
	_sandbox.stop()
	_stage.set_preview_visible(true)
	_toolbar.trial_btn.text = "▶ 试跑"
	ThemeLib.apply_chip_button_style(_toolbar.trial_btn)
	_trial_chip.visible = false
	_set_status("已切回静态标定模式", false)


func _bind_commands() -> void:
	_commands.active_tab = _active_tab
	_commands.toolbar = _toolbar
	_commands.monster_panel = _monster_panel
	_commands.fx_panel = _fx_panel
	_commands.soul_view = _soul_view
	_commands.vessel_view = _vessel_view
	_commands.stage = _stage
	_commands.tab_requested.connect(_switch_tab)
	_commands.save_requested.connect(_save_active_tab)
	_commands.undo_requested.connect(_undo_active_tab)
	_commands.redo_requested.connect(_redo_active_tab)
	_commands.toggle_requested.connect(_toggle_stage_panels)
	_commands.panels_changed.connect(_set_stage_panels_hidden)
	_commands.weather_changed.connect(_update_weather_btn)
	_commands.trial_requested.connect(_on_toggle_trial)


func _jump_to_soul(soul_id: String) -> void:
	_switch_tab(WorkbenchCommands.TabMode.SOUL)
	if _soul_view != null and _soul_view.has_method("select_soul_by_folder"):
		_soul_view.call("select_soul_by_folder", soul_id)
	_set_status("已跳转到魂灵：%s" % soul_id, false)


func _jump_to_vessel(vessel_id: String) -> void:
	_switch_tab(WorkbenchCommands.TabMode.VESSEL)
	if _vessel_view != null and _vessel_view.has_method("select_vessel_by_folder"):
		_vessel_view.call("select_vessel_by_folder", vessel_id)
	_set_status("已跳转到魂器：%s" % vessel_id, false)


func _jump_to_scanline_vessel(folder: String) -> void:
	_switch_tab(WorkbenchCommands.TabMode.SCANLINE)
	if _scanline_panel != null:
		_scanline_panel.select_vessel_by_folder(folder)
	_set_status("已在扫描线测试中载入魂器：%s" % folder, false)
