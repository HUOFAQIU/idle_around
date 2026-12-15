class_name WorkbenchFxPanel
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
signal open_monster_requested(monster_idx: int)

const ThemeLib := preload("res://engine_tools/workbench/ui/workbench_theme.gd")
const UndoStackScript := preload("res://engine_tools/workbench/ui/workbench_undo_stack.gd")

const StudioData := preload("res://engine_tools/workbench/monster/workbench_monster_data.gd")
const StudioStage := preload("res://engine_tools/workbench/workbench_stage.gd")

const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)

var _tuner := WorkbenchFxTuner.new()
var _data: StudioData
var _stage: StudioStage
var _target_monster_idx: int = 0
var _last_action: Callable
var _active_cue_tag: String = ""

var _cue_defaults: Dictionary = {}
var _cue_tags: Array[String] = []
var _undo_stack := UndoStackScript.new()
var _dirty: bool = false
var _dirty_cues: Dictionary = {}
var _left_panel: PanelContainer
var _right_panel: PanelContainer
var _target_opt: OptionButton


func setup(data: StudioData, stage: StudioStage) -> void:
	_tuner.field_changed.connect(_set_cue_field)
	_tuner.shader_reset.connect(_on_shader_reset)
	_data = data
	_stage = stage
	_target_monster_idx = _default_target_monster_idx()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_left_panel()
	_build_right_panel()
	_populate_target_dropdown()
	if not _cue_tags.is_empty():
		_load_cue_into_tuner(_cue_tags[0])


func on_tab_shown() -> void:
	if _stage == null:
		return
	var profile: PlayerProfile = null
	for ch in CharacterCatalog.all():
		if ch != null and ch.profile != null:
			profile = ch.profile
			break
	_stage.set_player_profile(profile)
	var vessel: SoulVesselData = null
	if _data != null and not _data.vessels.is_empty():
		vessel = _data.vessels[0].get("resource") as SoulVesselData
	_stage.set_attached_vessel(vessel)
	_stage.set_anim_mode(StudioStage.AnimMode.IDLE)
	_stage.set_dummy_visible(true)
	_populate_target_dropdown()
	_apply_target_monster()


func handle_shortcut(ke: InputEventKey) -> bool:
	if not visible:
		return false
	if ke.keycode == KEY_R and _last_action.is_valid():
		_last_action.call()
		return true
	var num_idx: int = -1
	if ke.keycode >= KEY_1 and ke.keycode <= KEY_9:
		num_idx = ke.keycode - KEY_1
	if num_idx >= 0 and num_idx < _cue_tags.size():
		_trigger_cue(_cue_tags[num_idx])
		return true
	return false


func set_side_panels_visible(on: bool) -> void:
	if _left_panel != null:
		_left_panel.visible = on
	if _right_panel != null:
		_right_panel.visible = on


func _make_panel_style() -> StyleBoxFlat:
	return ThemeLib.make_panel_style(0.88, 6, 10, 8)


func _build_left_panel() -> void:
	_left_panel = PanelContainer.new()
	_left_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_left_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left_panel.offset_left = 10
	_left_panel.offset_right = 310
	_left_panel.offset_top = 98
	_left_panel.offset_bottom = -12
	add_child(_left_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)

	var title := Label.new()
	title.text = "特效 / Cue 触发器"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	vbox.add_child(title)

	_add_target_controls(vbox)

	_add_playback_controls(vbox)

	vbox.add_child(HSeparator.new())

	_add_cue_buttons(vbox)

	vbox.add_child(HSeparator.new())
	var extra_row := HBoxContainer.new()
	extra_row.add_theme_constant_override("separation", 6)
	vbox.add_child(extra_row)

	var shatter_btn := Button.new()
	shatter_btn.text = "模拟死亡爆散"
	shatter_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shatter_btn.pressed.connect(_trigger_shatter)
	extra_row.add_child(shatter_btn)

	var loot_btn := Button.new()
	loot_btn.text = "掉落光柱"
	loot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loot_btn.pressed.connect(_trigger_loot)
	extra_row.add_child(loot_btn)


func _add_target_controls(vbox: VBoxContainer) -> void:
	var target_row := HBoxContainer.new()
	target_row.add_theme_constant_override("separation", 6)
	vbox.add_child(target_row)

	var target_lbl := Label.new()
	target_lbl.text = "靶子"
	target_lbl.add_theme_color_override("font_color", SUB_COLOR)
	target_row.add_child(target_lbl)

	_target_opt = OptionButton.new()
	_target_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_opt.clip_text = true
	_target_opt.focus_mode = Control.FOCUS_NONE
	_target_opt.tooltip_text = "选择右侧受击怪物靶子（验证不同体型与受击高度）"
	_target_opt.item_selected.connect(_on_target_selected)
	target_row.add_child(_target_opt)

	var jump_monster_btn := Button.new()
	jump_monster_btn.text = "↗"
	jump_monster_btn.focus_mode = Control.FOCUS_NONE
	jump_monster_btn.tooltip_text = "跳到「怪物/主角」编辑当前靶子的受击高度"
	ThemeLib.apply_chip_button_style(jump_monster_btn)
	jump_monster_btn.pressed.connect(func() -> void:
		open_monster_requested.emit(_target_monster_idx)
	)
	target_row.add_child(jump_monster_btn)


func _add_playback_controls(vbox: VBoxContainer) -> void:
	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 4)
	vbox.add_child(spd_row)
	var spd_lbl := Label.new()
	spd_lbl.text = "倍速"
	spd_lbl.add_theme_color_override("font_color", SUB_COLOR)
	spd_row.add_child(spd_lbl)
	for rate in [0.25, 0.5, 1.0]:
		var b := Button.new()
		b.text = "%sx" % str(rate)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var r_val: float = rate
		b.pressed.connect(func() -> void: _stage.set_time_scale(r_val))
		spd_row.add_child(b)


func _add_cue_buttons(vbox: VBoxContainer) -> void:
	_cue_tags.clear()
	var keys := _available_cue_tags()
	for i in range(keys.size()):
		var tag := keys[i]
		var cue_def := BattleCuePresets.get_def(tag)
		if cue_def == null:
			continue
		_cue_tags.append(tag)
		_snapshot_cue_defaults(tag, cue_def)
		var btn := Button.new()
		var disp := cue_def.display_name if not cue_def.display_name.is_empty() else tag
		btn.text = "[%d] %s" % [i + 1, disp] if i < 9 else disp
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_trigger_cue.bind(tag))
		vbox.add_child(btn)


func _available_cue_tags() -> Array[String]:
	var keys: Array[String] = []
	for opt in BattleCuePresets.hit_cue_options():
		var t := String(opt.get("tag", ""))
		if not t.is_empty() and not keys.has(t):
			keys.append(t)
	for st in ["Cue.Status.Heal", "Cue.Status.Shield", "Cue.Status.Freeze", "Cue.Status.Poison", "Cue.Status.Burn"]:
		if BattleCuePresets.get_def(st) != null and not keys.has(st):
			keys.append(st)
	return keys


func _build_right_panel() -> void:
	_right_panel = PanelContainer.new()
	_right_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_right_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_right_panel.offset_left = -340
	_right_panel.offset_right = -10
	_right_panel.offset_top = 98
	_right_panel.offset_bottom = -12
	add_child(_right_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)

	_tuner.build_cue_controls(vbox)
	var cue_btn_row := HBoxContainer.new()
	cue_btn_row.add_theme_constant_override("separation", 6)
	vbox.add_child(cue_btn_row)
	var save_btn := Button.new()
	save_btn.text = "保存到 .tres"
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.pressed.connect(_save_active_cue)
	cue_btn_row.add_child(save_btn)
	var reset_btn := Button.new()
	reset_btn.text = "还原 Cue"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.pressed.connect(_reset_active_cue)
	cue_btn_row.add_child(reset_btn)

	_tuner.add_shader_controls(vbox, _stage.get_fx())


func _snapshot_cue_defaults(tag: String, cue_def: BattleCueDef) -> void:
	_cue_defaults[tag] = {
		"color": cue_def.color,
		"spark_color": cue_def.spark_color,
		"radius": cue_def.radius,
		"duration": cue_def.duration,
		"rise": cue_def.rise,
		"spark_count": cue_def.spark_count,
		"spark_speed": cue_def.spark_speed,
		"sfx_volume": cue_def.sfx_volume,
	}


func _load_cue_into_tuner(tag: String) -> void:
	var cue_def := BattleCuePresets.get_def(tag)
	if cue_def == null:
		return
	if not _cue_defaults.has(tag):
		_snapshot_cue_defaults(tag, cue_def)
	_active_cue_tag = tag
	_tuner.sync_controls(tag, cue_def)


func _set_cue_field(field: String, val: Variant) -> void:
	if _tuner.syncing_tuner or _active_cue_tag.is_empty():
		return
	var cue_def := BattleCuePresets.get_def(_active_cue_tag)
	if cue_def == null:
		return
	var before := _capture_cue_snapshot(cue_def)
	cue_def.set(field, val)
	_undo_stack.push(
			"调整 Cue %s" % field,
			before,
			_capture_cue_snapshot(cue_def),
			"cue_%s_%s" % [_active_cue_tag, field]
	)
	_sync_cue_dirty_from_defaults(_active_cue_tag, cue_def)


func _save_active_cue() -> void:
	if _active_cue_tag.is_empty():
		return
	var cue_def := BattleCuePresets.get_def(_active_cue_tag)
	if cue_def == null or cue_def.resource_path.is_empty():
		status_changed.emit("保存失败：当前 Cue 无资源路径", true)
		return
	var err := ResourceSaver.save(cue_def, cue_def.resource_path)
	if err == OK:
		_snapshot_cue_defaults(_active_cue_tag, cue_def)
		_dirty_cues.erase(_active_cue_tag)
		_refresh_dirty_state()
		status_changed.emit("已保存 Cue：%s" % cue_def.resource_path.get_file(), false)
	else:
		status_changed.emit("保存 Cue 失败（错误码 %d）" % err, true)


func _reset_active_cue() -> void:
	if _active_cue_tag.is_empty():
		return
	var cur := BattleCuePresets.get_def(_active_cue_tag)
	if cur == null:
		return
	var before := _capture_cue_snapshot(cur)
	var snap: Dictionary = _cue_defaults.get(_active_cue_tag, {})
	if not snap.is_empty():
		_apply_cue_snapshot(cur, snap)
	var pushed := _undo_stack.push("还原 Cue %s" % cur.display_name, before, _capture_cue_snapshot(cur))
	_trigger_cue(_active_cue_tag, false)
	_dirty_cues.erase(_active_cue_tag)
	_refresh_dirty_state()
	if pushed:
		action_toast_requested.emit("已还原 Cue：%s" % cur.display_name, "info", "撤销", undo_last, 4.5)
	else:
		status_changed.emit("Cue「%s」已是默认值" % cur.display_name, false)


func _on_shader_reset() -> void:
	if _last_action.is_valid():
		_last_action.call()
	status_changed.emit("已还原全部 2D Shader 参数", false)


func _trigger_cue(tag: String, announce: bool = true) -> void:
	_last_action = _trigger_cue.bind(tag)
	_load_cue_into_tuner(tag)
	var disp := _stage.trigger_cue_demo(tag, false)
	if announce:
		status_changed.emit("已触发 Cue：%s" % disp, false)


func _trigger_shatter() -> void:
	_last_action = _trigger_shatter
	_stage.trigger_dummy_shatter()
	status_changed.emit("已触发：靶子模拟死亡爆散", false)


func _trigger_loot() -> void:
	_last_action = _trigger_loot
	_stage.trigger_loot_demo()
	status_changed.emit("已触发：掉落光柱（普通 + Boss）", false)


func save_current() -> void:
	_save_active_cue()


func trigger_cue_by_tag(tag: String) -> void:
	if tag.is_empty():
		return
	_trigger_cue(tag)


func get_palette_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tag in _cue_tags:
		var cue_def := BattleCuePresets.get_def(tag)
		var disp := (
				cue_def.display_name
				if (cue_def != null and not cue_def.display_name.is_empty())
				else tag
		)
		out.append({
			"tag": tag,
			"title": disp,
			"keywords": "fx cue 特效 %s %s" % [disp, tag],
		})
	return out


func _set_dirty(is_dirty: bool) -> void:
	if _dirty == is_dirty:
		return
	_dirty = is_dirty
	dirty_changed.emit(_dirty)


func _refresh_dirty_state() -> void:
	_set_dirty(not _dirty_cues.is_empty())


func _sync_cue_dirty_from_defaults(tag: String, cue_def: BattleCueDef) -> void:
	var def_snap: Dictionary = _cue_defaults.get(tag, {})
	if def_snap.is_empty():
		_dirty_cues[tag] = true
		_refresh_dirty_state()
		return
	var is_clean := (
			cue_def.color.is_equal_approx(def_snap["color"] as Color)
			and cue_def.spark_color.is_equal_approx(def_snap["spark_color"] as Color)
			and is_equal_approx(cue_def.radius, float(def_snap["radius"]))
			and is_equal_approx(cue_def.duration, float(def_snap["duration"]))
			and is_equal_approx(cue_def.rise, float(def_snap["rise"]))
			and cue_def.spark_count == int(def_snap["spark_count"])
			and is_equal_approx(cue_def.spark_speed, float(def_snap["spark_speed"]))
			and is_equal_approx(cue_def.sfx_volume, float(def_snap["sfx_volume"]))
	)
	if is_clean:
		_dirty_cues.erase(tag)
	else:
		_dirty_cues[tag] = true
	_refresh_dirty_state()


func _capture_cue_snapshot(cue_def: BattleCueDef) -> Dictionary:
	return {
		"tag": _active_cue_tag,
		"color": cue_def.color,
		"spark_color": cue_def.spark_color,
		"radius": cue_def.radius,
		"duration": cue_def.duration,
		"rise": cue_def.rise,
		"spark_count": cue_def.spark_count,
		"spark_speed": cue_def.spark_speed,
		"sfx_volume": cue_def.sfx_volume,
	}


func _apply_cue_snapshot(cue_def: BattleCueDef, snap: Dictionary) -> void:
	cue_def.color = snap["color"] as Color
	cue_def.spark_color = snap["spark_color"] as Color
	cue_def.radius = float(snap["radius"])
	cue_def.duration = float(snap["duration"])
	cue_def.rise = float(snap["rise"])
	cue_def.spark_count = int(snap["spark_count"])
	cue_def.spark_speed = float(snap["spark_speed"])
	cue_def.sfx_volume = float(snap["sfx_volume"])


func undo_last() -> void:
	var rec := _undo_stack.pop_undo()
	if rec.is_empty():
		status_changed.emit("没有可撤销的 Cue 修改", true)
		return
	var snap: Dictionary = rec["before"] as Dictionary
	var tag := String(snap.get("tag", _active_cue_tag))
	var cue_def := BattleCuePresets.get_def(tag)
	if cue_def == null:
		return
	_apply_cue_snapshot(cue_def, snap)
	_load_cue_into_tuner(tag)
	_sync_cue_dirty_from_defaults(tag, cue_def)
	status_changed.emit("已撤销：%s" % String(rec.get("label", "")), false)


func redo_last() -> void:
	var rec := _undo_stack.pop_redo()
	if rec.is_empty():
		status_changed.emit("没有可重做的 Cue 修改", true)
		return
	var snap: Dictionary = rec["after"] as Dictionary
	var tag := String(snap.get("tag", _active_cue_tag))
	var cue_def := BattleCuePresets.get_def(tag)
	if cue_def == null:
		return
	_apply_cue_snapshot(cue_def, snap)
	_load_cue_into_tuner(tag)
	_sync_cue_dirty_from_defaults(tag, cue_def)
	status_changed.emit("已重做：%s" % String(rec.get("label", "")), false)


func _default_target_monster_idx() -> int:
	if _data == null:
		return 0
	for i in range(_data.monsters.size()):
		if String(_data.monsters[i].get("id", "")) == "green_slime_monster":
			return i
	return 0


func _populate_target_dropdown() -> void:
	if _target_opt == null:
		return
	_target_opt.clear()
	if _data == null or _data.monsters.is_empty():
		return
	for entry in _data.monsters:
		_target_opt.add_item(_format_monster_label(entry))
	_target_monster_idx = clampi(_target_monster_idx, 0, _data.monsters.size() - 1)
	_target_opt.select(_target_monster_idx)


func _on_target_selected(idx: int) -> void:
	if _data == null or idx < 0 or idx >= _data.monsters.size():
		return
	_target_monster_idx = idx
	_apply_target_monster()
	status_changed.emit("已切换受击靶子：%s" % _current_target_label(), false)


func _apply_target_monster() -> void:
	if _stage != null:
		var m: MonsterData = null
		if _data != null and _target_monster_idx >= 0 and _target_monster_idx < _data.monsters.size():
			m = _data.monsters[_target_monster_idx].get("resource") as MonsterData
		_stage.set_dummy_monster(m)
	if (
			_target_opt != null
			and _target_monster_idx >= 0
			and _target_monster_idx < _target_opt.item_count
	):
		_target_opt.select(_target_monster_idx)


func _format_monster_label(entry: Dictionary) -> String:
	var m := entry.get("resource") as MonsterData
	if m != null and not m.display_name.is_empty():
		return m.display_name
	return String(entry.get("id", "—"))


func _current_target_label() -> String:
	if _data == null or _target_monster_idx < 0 or _target_monster_idx >= _data.monsters.size():
		return "—"
	return _format_monster_label(_data.monsters[_target_monster_idx])
