class_name WorkbenchScanlineTuner
extends RefCounted

signal status_changed(msg: String, is_warn: bool)

const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)

var _sync_tuner: bool = false
var closeup_progress: float = 0.0
var closeup_mat: ShaderMaterial
var _enable_chk: CheckButton
var progress_slider: HSlider
var _progress_val: Label
var freeze_slider: HSlider
var _freeze_val: Label
var _band_slider: HSlider
var _band_val: Label
var _intensity_slider: HSlider
var _intensity_val: Label
var _line_color_btn: ColorPickerButton
var _freeze_color_btn: ColorPickerButton
var placed_items: Array[Dictionary] = []


func advance_sweep(dt: float, cd: float) -> void:
	var freeze_val := freeze_slider.value if freeze_slider != null else 0.0
	if freeze_val < 0.5:
		closeup_progress = fmod(closeup_progress + dt / cd, 1.0)
		if progress_slider != null:
			_sync_tuner = true
			progress_slider.value = closeup_progress
			_progress_val.text = "%.2f" % closeup_progress
			_sync_tuner = false
		if closeup_mat != null:
			closeup_mat.set_shader_parameter("progress", closeup_progress)
	for item in placed_items:
		var mat := item.get("mat") as ShaderMaterial
		var item_cd := maxf(float(item.get("cd", 3.0)), 0.5)
		if freeze_val < 0.5:
			var p := fmod(float(item.get("progress", 0.0)) + dt / item_cd, 1.0)
			item["progress"] = p
			if mat != null:
				mat.set_shader_parameter("progress", p)


func add_shader_sliders(right_box: VBoxContainer) -> void:
	_enable_chk = CheckButton.new()
	_enable_chk.text = "启用扫描线 (enable = 1.0)"
	_enable_chk.button_pressed = true
	_enable_chk.toggled.connect(func(on: bool) -> void:
		_apply_uniform_all("enable", 1.0 if on else 0.0)
	)
	right_box.add_child(_enable_chk)

	var p_pair := _add_slider(
			right_box,
			"扫描进度 progress",
			WorkbenchTheme.NumericRange.new(0.0, 1.0, 0.01, 0.0),
		func(v: float) -> void:
			if _sync_tuner:
				return
			closeup_progress = v
			_apply_uniform_all("progress", v)
	)
	progress_slider = p_pair[0]
	_progress_val = p_pair[1]

	var f_pair := _add_slider(
			right_box,
			"冰冻覆盖 freeze",
			WorkbenchTheme.NumericRange.new(0.0, 1.0, 0.02, 0.0),
		func(v: float) -> void:
			_apply_uniform_all("freeze", v)
	)
	freeze_slider = f_pair[0]
	_freeze_val = f_pair[1]

	var b_pair := _add_slider(
			right_box,
			"光带半宽 band_width",
			WorkbenchTheme.NumericRange.new(0.01, 0.5, 0.01, 0.16),
		func(v: float) -> void:
			_apply_uniform_all("band_width", v)
	)
	_band_slider = b_pair[0]
	_band_val = b_pair[1]

	var i_pair := _add_slider(
			right_box,
			"光带强度 intensity",
			WorkbenchTheme.NumericRange.new(0.0, 1.0, 0.02, 0.85),
		func(v: float) -> void:
			_apply_uniform_all("intensity", v)
	)
	_intensity_slider = i_pair[0]
	_intensity_val = i_pair[1]


func add_color_and_save_controls(right_box: VBoxContainer) -> void:
	var col_row := HBoxContainer.new()
	col_row.add_theme_constant_override("separation", 6)
	right_box.add_child(col_row)
	var lc_lbl := Label.new()
	lc_lbl.text = "光带色"
	col_row.add_child(lc_lbl)
	_line_color_btn = ColorPickerButton.new()
	_line_color_btn.color = Color(0.54902, 0.85098, 1.0, 1.0)
	_line_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line_color_btn.custom_minimum_size = Vector2(0, 26)
	_line_color_btn.color_changed.connect(func(c: Color) -> void: _apply_uniform_all("line_color", c))
	col_row.add_child(_line_color_btn)

	var fc_lbl := Label.new()
	fc_lbl.text = "冰霜色"
	col_row.add_child(fc_lbl)
	_freeze_color_btn = ColorPickerButton.new()
	_freeze_color_btn.color = Color(0.58, 0.86, 1.0, 1.0)
	_freeze_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_freeze_color_btn.custom_minimum_size = Vector2(0, 26)
	_freeze_color_btn.color_changed.connect(func(c: Color) -> void: _apply_uniform_all("freeze_color", c))
	col_row.add_child(_freeze_color_btn)

	right_box.add_child(HSeparator.new())
	var save_btn := Button.new()
	save_btn.text = "复制扫光参数摘要"
	save_btn.pressed.connect(_on_copy_scanline_params)
	right_box.add_child(save_btn)

	var def_btn := Button.new()
	def_btn.text = "还原 Shader 默认参数"
	def_btn.pressed.connect(_on_reset_defaults)
	right_box.add_child(def_btn)


func _add_slider(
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
	lbl.custom_minimum_size = Vector2(138, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = limits.minimum
	sl.max_value = limits.maximum
	sl.step = limits.step
	sl.value = limits.initial
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sl)
	var vl := Label.new()
	vl.custom_minimum_size = Vector2(40, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.text = "%.2f" % limits.initial
	row.add_child(vl)
	sl.value_changed.connect(func(v: float) -> void:
		vl.text = "%.2f" % v
		cb.call(v)
	)
	return [sl, vl]


func load_tuner_from_soul(soul: SoulData) -> void:
	var src_mat := soul.material as ShaderMaterial
	var lc := Color(0.54902, 0.85098, 1.0, 1.0)
	var fc := Color(0.58, 0.86, 1.0, 1.0)
	var bw: float = 0.16
	var inten: float = 0.85
	if src_mat != null:
		var v_lc: Variant = src_mat.get_shader_parameter("line_color")
		if v_lc is Color:
			lc = v_lc as Color
		var v_fc: Variant = src_mat.get_shader_parameter("freeze_color")
		if v_fc is Color:
			fc = v_fc as Color
		var v_bw: Variant = src_mat.get_shader_parameter("band_width")
		if v_bw is float:
			bw = float(v_bw)
		var v_in: Variant = src_mat.get_shader_parameter("intensity")
		if v_in is float:
			inten = float(v_in)
	_sync_tuner = true
	_line_color_btn.color = lc
	_freeze_color_btn.color = fc
	_band_slider.value = bw
	_band_val.text = "%.2f" % bw
	_intensity_slider.value = inten
	_intensity_val.text = "%.2f" % inten
	_sync_tuner = false
	apply_all_tuner_params_to(closeup_mat)


func apply_all_tuner_params_to(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("enable", 1.0 if _enable_chk.button_pressed else 0.0)
	mat.set_shader_parameter("progress", closeup_progress)
	mat.set_shader_parameter("freeze", freeze_slider.value)
	mat.set_shader_parameter("band_width", _band_slider.value)
	mat.set_shader_parameter("intensity", _intensity_slider.value)
	mat.set_shader_parameter("line_color", _line_color_btn.color)
	mat.set_shader_parameter("freeze_color", _freeze_color_btn.color)


func _apply_uniform_all(param_name: String, val: Variant) -> void:
	if closeup_mat != null:
		closeup_mat.set_shader_parameter(param_name, val)
	for item in placed_items:
		var m := item.get("mat") as ShaderMaterial
		if m != null:
			m.set_shader_parameter(param_name, val)


func _on_copy_scanline_params() -> void:
	var summary := "line_color=%s band_width=%.2f intensity=%.2f freeze_color=%s" % [
		str(_line_color_btn.color),
		_band_slider.value,
		_intensity_slider.value,
		str(_freeze_color_btn.color),
	]
	DisplayServer.clipboard_set(summary)
	status_changed.emit("已复制扫光参数摘要：%s" % summary, false)


func _on_reset_defaults() -> void:
	_line_color_btn.color = Color(0.54902, 0.85098, 1.0, 1.0)
	_freeze_color_btn.color = Color(0.58, 0.86, 1.0, 1.0)
	_band_slider.value = 0.16
	_intensity_slider.value = 0.85
	freeze_slider.value = 0.0
	_enable_chk.button_pressed = true
	apply_all_tuner_params_to(closeup_mat)
	for item in placed_items:
		apply_all_tuner_params_to(item.get("mat") as ShaderMaterial)
	status_changed.emit("已还原扫描线默认 Shader 参数", false)
