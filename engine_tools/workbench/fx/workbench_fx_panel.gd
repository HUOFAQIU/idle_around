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
signal cycle_target_requested
signal open_monster_tab_requested

const ThemeLib := preload("res://engine_tools/workbench/ui/workbench_theme.gd")
const SectionScript := preload("res://engine_tools/workbench/ui/workbench_section.gd")
const UndoStackScript := preload("res://engine_tools/workbench/ui/workbench_undo_stack.gd")

const StudioStage := preload("res://engine_tools/workbench/workbench_stage.gd")

const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)

var _stage: StudioStage
var _target_on_subject: bool = false
var _auto_loop: bool = false
var _loop_timer: float = 0.0
var _last_action: Callable
var _active_cue_tag: String = ""
var _syncing_tuner: bool = false

var _tuner_title: Label
var _cue_color_btn: ColorPickerButton
var _spark_color_btn: ColorPickerButton
var _cue_sliders: Dictionary = {}
var _cue_value_labels: Dictionary = {}
var _cue_defaults: Dictionary = {}
var _shader_entries: Array[Dictionary] = []
var _cue_tags: Array[String] = []
var _undo_stack := UndoStackScript.new()
var _dirty: bool = false
var _dirty_cues: Dictionary = {}
var _left_panel: PanelContainer
var _right_panel: PanelContainer
var _target_chip_lbl: Label


func setup(stage: StudioStage) -> void:
	_stage = stage
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_left_panel()
	_build_right_panel()
	if not _cue_tags.is_empty():
		_load_cue_into_tuner(_cue_tags[0])


func step(delta: float) -> void:
	if not visible or not _auto_loop or not _last_action.is_valid():
		return
	var dt := minf(delta, 0.05) * (_stage.get_time_scale() if _stage != null else 1.0)
	_loop_timer += dt
	if _loop_timer >= 1.15:
		_loop_timer = 0.0
		_last_action.call()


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
	var target_chk := CheckButton.new()
	target_chk.text = "打在当前怪物身上（验证受击高度）"
	target_chk.button_pressed = _target_on_subject
	target_chk.toggled.connect(func(on: bool) -> void: _target_on_subject = on)
	vbox.add_child(target_chk)

	var target_row := HBoxContainer.new()
	target_row.add_theme_constant_override("separation", 4)
	vbox.add_child(target_row)

	_target_chip_lbl = Label.new()
	_target_chip_lbl.text = "靶子: —"
	_target_chip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_target_chip_lbl.clip_text = true
	_target_chip_lbl.add_theme_font_size_override("font_size", 12)
	_target_chip_lbl.add_theme_color_override("font_color", ThemeLib.ACTIVE_TAB_COLOR)
	target_row.add_child(_target_chip_lbl)

	var next_target_btn := Button.new()
	next_target_btn.text = "换靶子"
	next_target_btn.focus_mode = Control.FOCUS_NONE
	next_target_btn.tooltip_text = "快速切换下一个怪物作为受击目标"
	ThemeLib.apply_chip_button_style(next_target_btn)
	next_target_btn.pressed.connect(func() -> void: cycle_target_requested.emit())
	target_row.add_child(next_target_btn)

	var jump_monster_btn := Button.new()
	jump_monster_btn.text = "↗"
	jump_monster_btn.focus_mode = Control.FOCUS_NONE
	jump_monster_btn.tooltip_text = "跳回「怪物/主角」调整该怪物的受击高度"
	ThemeLib.apply_chip_button_style(jump_monster_btn)
	jump_monster_btn.pressed.connect(func() -> void: open_monster_tab_requested.emit())
	target_row.add_child(jump_monster_btn)


func _add_playback_controls(vbox: VBoxContainer) -> void:
	var loop_chk := CheckButton.new()
	loop_chk.text = "自动循环播放 (1.15s)"
	loop_chk.button_pressed = false
	loop_chk.toggled.connect(func(on: bool) -> void:
		_auto_loop = on
		_loop_timer = 0.0
	)
	vbox.add_child(loop_chk)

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

	_tuner_title = Label.new()
	_tuner_title.text = "Cue 实时调参"
	_tuner_title.add_theme_font_size_override("font_size", 14)
	_tuner_title.add_theme_color_override("font_color", TITLE_COLOR)
	vbox.add_child(_tuner_title)

	var col_row := HBoxContainer.new()
	col_row.add_theme_constant_override("separation", 6)
	vbox.add_child(col_row)
	var c1 := Label.new()
	c1.text = "主色"
	col_row.add_child(c1)
	_cue_color_btn = ColorPickerButton.new()
	_cue_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cue_color_btn.custom_minimum_size = Vector2(0, 24)
	_cue_color_btn.color_changed.connect(func(c: Color) -> void: _set_cue_field("color", c))
	col_row.add_child(_cue_color_btn)
	var c2 := Label.new()
	c2.text = "火花"
	col_row.add_child(c2)
	_spark_color_btn = ColorPickerButton.new()
	_spark_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spark_color_btn.custom_minimum_size = Vector2(0, 24)
	_spark_color_btn.color_changed.connect(func(c: Color) -> void: _set_cue_field("spark_color", c))
	col_row.add_child(_spark_color_btn)

	_add_cue_slider(vbox, "radius", "半径", WorkbenchTheme.NumericRange.new(0.3, 12.0, 0.1))
	_add_cue_slider(vbox, "duration", "时长", WorkbenchTheme.NumericRange.new(0.08, 2.0, 0.02))
	_add_cue_slider(vbox, "rise", "抬升", WorkbenchTheme.NumericRange.new(0.0, 2.0, 0.02))
	_add_cue_slider(vbox, "spark_count", "火花数", WorkbenchTheme.NumericRange.new(0.0, 32.0, 1.0))
	_add_cue_slider(vbox, "spark_speed", "火花速", WorkbenchTheme.NumericRange.new(0.5, 12.0, 0.1))
	_add_cue_slider(vbox, "sfx_volume", "音量", WorkbenchTheme.NumericRange.new(0.0, 1.0, 0.02))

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

	_add_shader_controls(vbox)


func _add_shader_controls(vbox: VBoxContainer) -> void:
	vbox.add_child(HSeparator.new())
	var sh_sec := SectionScript.new("2D 特效 Shader 参数", false, "8 项")
	vbox.add_child(sh_sec)
	var sh_box := sh_sec.content

	_shader_entries.clear()
	var fx := _stage.get_fx()
	_add_shader_slider(
			sh_box, fx.get_ring_material(), "u_width_scale", "环宽",
			WorkbenchTheme.NumericRange.new(0.3, 2.5, 0.05, 1.0)
	)
	_add_shader_slider(
			sh_box, fx.get_ring_material(), "u_wobble", "环波纹",
			WorkbenchTheme.NumericRange.new(0.0, 2.0, 0.05, 0.6)
	)
	_add_shader_slider(
			sh_box, fx.get_ring_material(), "u_softness", "环柔边",
			WorkbenchTheme.NumericRange.new(0.25, 2.5, 0.05, 1.0)
	)
	_add_shader_slider(
			sh_box, fx.get_spark_material(), "u_star_sharp", "星芒度",
			WorkbenchTheme.NumericRange.new(0.0, 1.0, 0.05, 0.45)
	)
	_add_shader_slider(
			sh_box, fx.get_spark_material(), "u_softness", "火花柔边",
			WorkbenchTheme.NumericRange.new(0.35, 2.5, 0.05, 1.0)
	)
	_add_shader_slider(
			sh_box, fx.get_slash_material(), "u_width_scale", "刀光宽",
			WorkbenchTheme.NumericRange.new(0.3, 2.2, 0.05, 1.0)
	)
	_add_shader_slider(
			sh_box, fx.get_slash_material(), "u_glow", "刀光辉光",
			WorkbenchTheme.NumericRange.new(0.0, 2.0, 0.05, 1.0)
	)
	_add_shader_slider(
			sh_box, fx.get_puff_material(), "u_softness", "烟尘柔边",
			WorkbenchTheme.NumericRange.new(0.35, 2.2, 0.05, 1.0)
	)

	var reset_sh_btn := Button.new()
	reset_sh_btn.text = "还原 Shader 参数"
	reset_sh_btn.pressed.connect(_reset_shader_params)
	sh_box.add_child(reset_sh_btn)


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


func _add_cue_slider(
		parent: VBoxContainer,
		field: String,
		label_text: String,
		limits: WorkbenchTheme.NumericRange
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(64, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = limits.minimum
	sl.max_value = limits.maximum
	sl.step = limits.step
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sl)
	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(42, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val_lbl)
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%d" % int(round(v)) if limits.step >= 1.0 else "%.2f" % v
		if not _syncing_tuner:
			if field == "spark_count":
				_set_cue_field(field, int(round(v)))
			else:
				_set_cue_field(field, v)
	)
	_cue_sliders[field] = sl
	_cue_value_labels[field] = val_lbl
	parent.add_child(row)


func _add_shader_slider(
		parent: VBoxContainer,
		mat: ShaderMaterial,
		uniform_name: String,
		label_text: String,
		limits: WorkbenchTheme.NumericRange
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(64, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = limits.minimum
	sl.max_value = limits.maximum
	sl.step = limits.step
	sl.value = limits.initial
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sl)
	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(42, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.text = "%.2f" % limits.initial
	row.add_child(val_lbl)
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.2f" % v
		if mat != null:
			mat.set_shader_parameter(uniform_name, v)
	)
	if mat != null:
		mat.set_shader_parameter(uniform_name, limits.initial)
	_shader_entries.append({
		"mat": mat,
		"uniform": uniform_name,
		"slider": sl,
		"label": val_lbl,
		"default": limits.initial,
	})
	parent.add_child(row)


func _load_cue_into_tuner(tag: String) -> void:
	var cue_def := BattleCuePresets.get_def(tag)
	if cue_def == null:
		return
	if not _cue_defaults.has(tag):
		_snapshot_cue_defaults(tag, cue_def)
	_active_cue_tag = tag
	_syncing_tuner = true
	var title_name := cue_def.display_name if not cue_def.display_name.is_empty() else tag
	_tuner_title.text = "Cue 调参：%s" % title_name
	_cue_color_btn.color = cue_def.color
	_spark_color_btn.color = cue_def.spark_color
	_set_slider_synced("radius", cue_def.radius, false)
	_set_slider_synced("duration", cue_def.duration, false)
	_set_slider_synced("rise", cue_def.rise, false)
	_set_slider_synced("spark_count", float(cue_def.spark_count), true)
	_set_slider_synced("spark_speed", cue_def.spark_speed, false)
	_set_slider_synced("sfx_volume", cue_def.sfx_volume, false)
	_syncing_tuner = false


func _set_slider_synced(field: String, val: float, is_int: bool) -> void:
	var sl := _cue_sliders[field] as HSlider
	var lbl := _cue_value_labels[field] as Label
	sl.set_value_no_signal(val)
	lbl.text = "%d" % int(round(val)) if is_int else "%.2f" % val


func _set_cue_field(field: String, val: Variant) -> void:
	if _syncing_tuner or _active_cue_tag.is_empty():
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


func _reset_shader_params() -> void:
	for entry in _shader_entries:
		var mat := entry["mat"] as ShaderMaterial
		var sl := entry["slider"] as HSlider
		var lbl := entry["label"] as Label
		var def_v := float(entry["default"])
		if mat != null:
			mat.set_shader_parameter(String(entry["uniform"]), def_v)
		sl.set_value_no_signal(def_v)
		lbl.text = "%.2f" % def_v
	if _last_action.is_valid():
		_last_action.call()
	status_changed.emit("已还原全部 2D Shader 参数", false)


func _trigger_cue(tag: String, announce: bool = true) -> void:
	_last_action = _trigger_cue.bind(tag)
	_loop_timer = 0.0
	_load_cue_into_tuner(tag)
	var disp := _stage.trigger_cue_demo(tag, _target_on_subject)
	if announce:
		status_changed.emit("已触发 Cue：%s" % disp, false)


func _trigger_shatter() -> void:
	_last_action = _trigger_shatter
	_loop_timer = 0.0
	_stage.trigger_shatter()
	status_changed.emit("已触发：模拟死亡爆散", false)


func _trigger_loot() -> void:
	_last_action = _trigger_loot
	_loop_timer = 0.0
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


func set_target_subject_label(label: String) -> void:
	if _target_chip_lbl != null:
		_target_chip_lbl.text = "靶子: %s" % label
