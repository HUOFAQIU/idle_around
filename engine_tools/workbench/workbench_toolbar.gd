class_name WorkbenchToolbar
extends RefCounted

signal map_selected(index: int)
signal weather_changed
signal status_changed(message: String, warning: bool)
signal trial_requested
signal panels_changed(hidden: bool, notify: bool)

const ThemeLib := preload("res://engine_tools/workbench/ui/workbench_theme.gd")

var table: WorkbenchMonsterTable
var _stage: WorkbenchStage
var stage_toolbar: PanelContainer
var map_opt: OptionButton
var weather_btn: Button
var _grass_btn: Button
var post_pixel_btn: Button
var _guides_btn: Button
var nine_rings_btn: Button
var _dummy_btn: Button
var trial_btn: Button
var panels_toggle_btn: Button


func build_stage_toolbar(host: Control, stage: WorkbenchStage) -> void:
	_stage = stage
	stage_toolbar = PanelContainer.new()
	stage_toolbar.add_theme_stylebox_override("panel", ThemeLib.make_capsule_style())
	stage_toolbar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	stage_toolbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	stage_toolbar.offset_top = 56
	stage_toolbar.offset_bottom = 92
	stage_toolbar.z_index = 20
	host.add_child(stage_toolbar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 5)
	stage_toolbar.add_child(hbox)

	map_opt = OptionButton.new()
	map_opt.custom_minimum_size = Vector2(96, 0)
	map_opt.focus_mode = Control.FOCUS_NONE
	map_opt.tooltip_text = "切换 3D 舞台地图"
	map_opt.item_selected.connect(map_selected.emit)
	hbox.add_child(map_opt)

	weather_btn = _make_stage_btn("天气", false, "循环切换舞台天气效果")
	weather_btn.pressed.connect(func() -> void:
		_stage.cycle_weather()
		weather_changed.emit()
	)
	hbox.add_child(weather_btn)

	var closeup_btn := _make_stage_btn("特写", false, "拉近镜头查看模型细节 (H=6.0)")
	closeup_btn.pressed.connect(func() -> void: _stage.set_view_height(6.0))
	hbox.add_child(closeup_btn)

	var battle_view_btn := _make_stage_btn("战场", false, "恢复默认实战俯视视角")
	battle_view_btn.pressed.connect(func() -> void: _stage.reset_to_battle_view())
	hbox.add_child(battle_view_btn)

	hbox.add_child(VSeparator.new())

	_add_stage_toggles(hbox)

	hbox.add_child(VSeparator.new())

	trial_btn = _make_stage_btn("▶ 试跑", false, "用当前怪物开启实时战斗沙盒")
	trial_btn.pressed.connect(trial_requested.emit)
	hbox.add_child(trial_btn)

	var table_btn := _make_stage_btn("总表", false, "打开全部怪物与魂灵反查总表")
	table_btn.pressed.connect(func() -> void:
		if table != null:
			table.open_table()
	)
	hbox.add_child(table_btn)

	panels_toggle_btn = _make_stage_btn("净屏 H", true, "隐藏/显示左右侧栏，纯粹审视 3D 舞台 (H)")
	panels_toggle_btn.toggled.connect(func(on: bool) -> void:
		panels_changed.emit(on, false)
	)
	hbox.add_child(panels_toggle_btn)


func _add_stage_toggles(hbox: HBoxContainer) -> void:
	_grass_btn = _make_stage_btn("草地", true, "显示/隐藏地表草地")
	_grass_btn.button_pressed = true
	_grass_btn.toggled.connect(func(on: bool) -> void: _stage.set_grass_visible(on))
	hbox.add_child(_grass_btn)

	post_pixel_btn = _make_stage_btn(
			"像素后处理",
			true,
			"开启/关闭主屏幕 2D 后处理（色调映射/暗角/抖动/颗粒）与像素化低分输出；关闭后以原生分辨率直出 3D 画面"
	)
	post_pixel_btn.button_pressed = _stage.is_post_pixel_enabled()
	post_pixel_btn.toggled.connect(func(on: bool) -> void:
		_stage.set_post_pixel_enabled(on)
		status_changed.emit(
				"已开启主屏幕 2D 后处理与像素化输出" if on else "已关闭主屏幕 2D 后处理与像素化输出（原生分辨率直出）",
				false
		)
	)
	hbox.add_child(post_pixel_btn)

	_guides_btn = _make_stage_btn(
			"辅助线",
			true,
			"红/绿环=碰撞半径 · 蓝环=交战范围 · 黄十字=受击高度 · 品红菱形=模型顶高"
	)
	_guides_btn.button_pressed = false
	_guides_btn.toggled.connect(func(on: bool) -> void: _stage.set_guides_visible(on))
	hbox.add_child(_guides_btn)

	nine_rings_btn = _make_stage_btn(
			"九环",
			true,
			"显示/隐藏九环范围参考线（青=近 / 黄=中 / 橙=远）"
	)
	nine_rings_btn.button_pressed = false
	nine_rings_btn.toggled.connect(func(on: bool) -> void: _stage.set_nine_rings_visible(on))
	hbox.add_child(nine_rings_btn)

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
