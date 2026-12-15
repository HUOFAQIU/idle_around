class_name WorkbenchCommands
extends RefCounted

signal tab_requested(mode: TabMode)
signal save_requested
signal undo_requested
signal redo_requested
signal toggle_requested
signal panels_changed(hidden: bool, notify: bool)
signal weather_changed
signal trial_requested

enum TabMode {
	MONSTER,
	FX,
	SOUL,
	VESSEL,
	SCANLINE,
}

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

var active_tab: TabMode
var toolbar: WorkbenchToolbar
var monster_panel: WorkbenchMonsterPanel
var fx_panel: WorkbenchFxPanel
var soul_view: Control
var vessel_view: Control
var stage: WorkbenchStage


func _is_3d_tab(mode: TabMode) -> bool:
	return mode == TabMode.MONSTER or mode == TabMode.FX


func collect_palette_items() -> Array[Dictionary]:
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
			"action": func() -> void: tab_requested.emit(target_mode),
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
		"action": save_requested.emit,
	})
	items.append({
		"category": "动作",
		"title": "撤销上一步修改",
		"hint": "Ctrl+Z",
		"keywords": "undo 撤销 退回",
		"priority": 27,
		"action": undo_requested.emit,
	})
	items.append({
		"category": "动作",
		"title": "重做已撤销修改",
		"hint": "Ctrl+Y",
		"keywords": "redo 重做 恢复",
		"priority": 26,
		"action": redo_requested.emit,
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
			if toolbar.table != null:
				toolbar.table.open_table(),
	})
	items.append({
		"category": "动作",
		"title": "切换九环范围参考线",
		"hint": "3D 舞台",
		"keywords": "rings nine 九环 范围",
		"priority": 20,
		"action": func() -> void:
			if not _is_3d_tab(active_tab):
				tab_requested.emit(TabMode.MONSTER)
			toolbar.nine_rings_btn.button_pressed = not toolbar.nine_rings_btn.button_pressed,
	})
	items.append({
		"category": "动作",
		"title": "开始 / 停止实战试跑",
		"hint": "Sandbox",
		"keywords": "trial sandbox 试跑 战斗",
		"priority": 20,
		"action": func() -> void:
			if active_tab != TabMode.MONSTER:
				tab_requested.emit(TabMode.MONSTER)
			trial_requested.emit(),
	})


func _add_view_commands(items: Array[Dictionary]) -> void:
	items.append({
		"category": "动作",
		"title": "隐藏 / 显示 3D 侧栏（净屏模式）",
		"hint": "H",
		"keywords": "hide panels focus 净屏 隐藏",
		"priority": 25,
		"action": func() -> void:
			if not _is_3d_tab(active_tab):
				tab_requested.emit(TabMode.MONSTER)
			toggle_requested.emit(),
	})
	items.append({
		"category": "动作",
		"title": "循环切换舞台天气",
		"hint": "3D 舞台",
		"keywords": "weather rain sunny 天气 下雨 晴天",
		"priority": 24,
		"action": func() -> void:
			if not _is_3d_tab(active_tab):
				tab_requested.emit(TabMode.MONSTER)
			stage.cycle_weather()
			weather_changed.emit(),
	})
	items.append({
		"category": "动作",
		"title": "切换主屏幕 2D 后处理与像素化输出",
		"hint": "3D 舞台",
		"keywords": "post process pixel 2d 后处理 像素 像素化 原生 分辨率",
		"priority": 23,
		"action": func() -> void:
			if not _is_3d_tab(active_tab):
				tab_requested.emit(TabMode.MONSTER)
			toolbar.post_pixel_btn.button_pressed = not toolbar.post_pixel_btn.button_pressed,
	})


func _add_monster_and_fx_commands(items: Array[Dictionary]) -> void:
	for entry in monster_panel.get_palette_entries():
		var idx := int(entry["subject_idx"])
		items.append({
			"category": String(entry["category"]),
			"title": String(entry["title"]),
			"hint": String(entry["hint"]),
			"keywords": String(entry["keywords"]),
			"priority": 14,
			"action": func() -> void:
				tab_requested.emit(TabMode.MONSTER)
				panels_changed.emit(false, false)
				monster_panel.select_subject(idx),
		})

	for entry in fx_panel.get_palette_entries():
		var tag := String(entry["tag"])
		items.append({
			"category": "特效",
			"title": String(entry["title"]),
			"hint": tag,
			"keywords": String(entry["keywords"]),
			"priority": 12,
			"action": func() -> void:
				tab_requested.emit(TabMode.FX)
				panels_changed.emit(false, false)
				fx_panel.trigger_cue_by_tag(tag),
		})


func _add_studio_commands(items: Array[Dictionary]) -> void:
	if soul_view.has_method("get_palette_entries"):
		var soul_entries: Variant = soul_view.call("get_palette_entries")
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
							tab_requested.emit(TabMode.SOUL)
							soul_view.call("select_soul_by_folder", folder),
					})

	if vessel_view.has_method("get_palette_entries"):
		var vessel_entries: Variant = vessel_view.call("get_palette_entries")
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
							tab_requested.emit(TabMode.VESSEL)
							vessel_view.call("select_vessel_by_folder", folder),
					})
