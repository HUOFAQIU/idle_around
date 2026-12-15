class_name WorkbenchFxTuner
extends RefCounted

signal field_changed(field: String, value: Variant)
signal shader_reset

const SectionScript := preload("res://engine_tools/workbench/ui/workbench_section.gd")
const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)

var syncing_tuner: bool = false
var _tuner_title: Label
var _cue_color_btn: ColorPickerButton
var _spark_color_btn: ColorPickerButton
var _cue_sliders: Dictionary = {}
var _cue_value_labels: Dictionary = {}
var _shader_entries: Array[Dictionary] = []


func build_cue_controls(vbox: VBoxContainer) -> void:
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
	_cue_color_btn.color_changed.connect(func(c: Color) -> void: field_changed.emit("color", c))
	col_row.add_child(_cue_color_btn)
	var c2 := Label.new()
	c2.text = "火花"
	col_row.add_child(c2)
	_spark_color_btn = ColorPickerButton.new()
	_spark_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spark_color_btn.custom_minimum_size = Vector2(0, 24)
	_spark_color_btn.color_changed.connect(func(c: Color) -> void: field_changed.emit("spark_color", c))
	col_row.add_child(_spark_color_btn)

	_add_cue_slider(vbox, "radius", "半径", WorkbenchTheme.NumericRange.new(0.3, 12.0, 0.1))
	_add_cue_slider(vbox, "duration", "时长", WorkbenchTheme.NumericRange.new(0.08, 2.0, 0.02))
	_add_cue_slider(vbox, "rise", "抬升", WorkbenchTheme.NumericRange.new(0.0, 2.0, 0.02))
	_add_cue_slider(vbox, "spark_count", "火花数", WorkbenchTheme.NumericRange.new(0.0, 32.0, 1.0))
	_add_cue_slider(vbox, "spark_speed", "火花速", WorkbenchTheme.NumericRange.new(0.5, 12.0, 0.1))
	_add_cue_slider(vbox, "sfx_volume", "音量", WorkbenchTheme.NumericRange.new(0.0, 1.0, 0.02))


func add_shader_controls(vbox: VBoxContainer, fx: BattleFxPool) -> void:
	vbox.add_child(HSeparator.new())
	var sh_sec := SectionScript.new("2D 特效 Shader 参数", false, "8 项")
	vbox.add_child(sh_sec)
	var sh_box := sh_sec.content

	_shader_entries.clear()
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
		if not syncing_tuner:
			if field == "spark_count":
				field_changed.emit(field, int(round(v)))
			else:
				field_changed.emit(field, v)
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


func sync_controls(tag: String, cue_def: BattleCueDef) -> void:
	syncing_tuner = true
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
	syncing_tuner = false


func _set_slider_synced(field: String, val: float, is_int: bool) -> void:
	var sl := _cue_sliders[field] as HSlider
	var lbl := _cue_value_labels[field] as Label
	sl.set_value_no_signal(val)
	lbl.text = "%d" % int(round(val)) if is_int else "%.2f" % val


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
	shader_reset.emit()
