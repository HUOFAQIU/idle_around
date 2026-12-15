class_name WorkbenchScanlinePanel
extends PanelContainer

signal status_changed(msg: String, is_warn: bool)

const SCANLINE_SHADER: Shader = preload("res://assets/shaders/soul_scanline.gdshader")
const VesselIo := preload("res://engine_tools/workbench/vessel/vessel_studio_io.gd")
const SoulIo := preload("res://engine_tools/workbench/soul/soul_studio_io.gd")

const PANEL_BG := Color(0.08, 0.10, 0.13, 0.94)
const PANEL_BORDER := Color(0.32, 0.38, 0.48, 0.92)
const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)
const CELL_PX: int = 58

var _vessels: Array[Dictionary] = []
var _souls: Array[Dictionary] = []
var _selected_vessel_idx: int = 0
var _selected_soul_idx: int = 0
var _placed_items: Array[Dictionary] = []

var _auto_sweep: bool = true
var _time_scale: float = 1.0
var _sync_tuner: bool = false
var _closeup_progress: float = 0.0
var _closeup_mat: ShaderMaterial

var _vessel_opt: OptionButton
var _soul_opt: OptionButton
var _vessel_info_lbl: Label
var _grid_stage: Control
var _closeup_rect: TextureRect
var _closeup_name_lbl: Label

var _enable_chk: CheckButton
var _progress_slider: HSlider
var _progress_val: Label
var _freeze_slider: HSlider
var _freeze_val: Label
var _band_slider: HSlider
var _band_val: Label
var _intensity_slider: HSlider
var _intensity_val: Label
var _line_color_btn: ColorPickerButton
var _freeze_color_btn: ColorPickerButton


func setup() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 10
	offset_right = -10
	offset_top = 58
	offset_bottom = -12
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	add_theme_stylebox_override("panel", sb)

	_closeup_mat = ShaderMaterial.new()
	_closeup_mat.shader = SCANLINE_SHADER
	_build_ui()
	reload_data()


func reload_data() -> void:
	_vessels = VesselIo.scan_vessels()
	_souls = SoulIo.scan_souls()
	_refresh_vessel_options()
	_refresh_soul_options()
	if not _vessels.is_empty():
		_select_vessel(clampi(_selected_vessel_idx, 0, _vessels.size() - 1))
	if not _souls.is_empty():
		_select_soul(clampi(_selected_soul_idx, 0, _souls.size() - 1))


func _refresh_vessel_options() -> void:
	_vessel_opt.clear()
	for v in _vessels:
		var res := v.get("vessel", v.get("resource")) as SoulVesselData
		var label := "%s (%dx%d)" % [
			res.item_name if (res != null and not res.item_name.is_empty()) else String(v.get("folder", "")),
			res.container_columns if res != null else 0,
			res.container_rows if res != null else 0,
		]
		_vessel_opt.add_item(label)


func _refresh_soul_options() -> void:
	_soul_opt.clear()
	for s in _souls:
		var res := s.get("soul", s.get("resource")) as SoulData
		var cd := _soul_cooldown(res)
		var label := "%s (%dx%d · %.1fs)" % [
			res.item_name if (res != null and not res.item_name.is_empty()) else String(s.get("folder", "")),
			res.columns if res != null else 1,
			res.rows if res != null else 1,
			cd,
		]
		_soul_opt.add_item(label)


func step(delta: float) -> void:
	if not visible:
		return
	var dt := minf(delta, 0.05) * _time_scale
	if _auto_sweep:
		var active_soul := _current_soul()
		var cd := maxf(_soul_cooldown(active_soul), 0.5)
		var freeze_val := _freeze_slider.value if _freeze_slider != null else 0.0
		if freeze_val < 0.5:
			_closeup_progress = fmod(_closeup_progress + dt / cd, 1.0)
			if _progress_slider != null:
				_sync_tuner = true
				_progress_slider.value = _closeup_progress
				_progress_val.text = "%.2f" % _closeup_progress
				_sync_tuner = false
			if _closeup_mat != null:
				_closeup_mat.set_shader_parameter("progress", _closeup_progress)
		for item in _placed_items:
			var mat := item.get("mat") as ShaderMaterial
			var item_cd := maxf(float(item.get("cd", 3.0)), 0.5)
			if freeze_val < 0.5:
				var p := fmod(float(item.get("progress", 0.0)) + dt / item_cd, 1.0)
				item["progress"] = p
				if mat != null:
					mat.set_shader_parameter("progress", p)


func _build_ui() -> void:
	var root_hbox := HBoxContainer.new()
	root_hbox.add_theme_constant_override("separation", 14)
	add_child(root_hbox)

	var left_box := VBoxContainer.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_box.size_flags_stretch_ratio = 1.45
	left_box.add_theme_constant_override("separation", 8)
	root_hbox.add_child(left_box)

	var l_title := Label.new()
	l_title.text = "魂器槽位 & 多魂灵扫描线联动预览"
	l_title.add_theme_font_size_override("font_size", 15)
	l_title.add_theme_color_override("font_color", TITLE_COLOR)
	left_box.add_child(l_title)

	_add_grid_controls(left_box)

	var grid_scroll := ScrollContainer.new()
	grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_box.add_child(grid_scroll)

	var grid_center := CenterContainer.new()
	grid_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_scroll.add_child(grid_center)

	_grid_stage = Control.new()
	_grid_stage.custom_minimum_size = Vector2(360, 140)
	grid_center.add_child(_grid_stage)

	var mid_box := _build_closeup(root_hbox)

	_add_playback_controls(mid_box)

	var right_box := VBoxContainer.new()
	right_box.custom_minimum_size = Vector2(320, 0)
	right_box.add_theme_constant_override("separation", 8)
	root_hbox.add_child(right_box)

	var r_title := Label.new()
	r_title.text = "soul_scanline.gdshader 实时调参"
	r_title.add_theme_font_size_override("font_size", 15)
	r_title.add_theme_color_override("font_color", TITLE_COLOR)
	right_box.add_child(r_title)

	_add_shader_sliders(right_box)

	_add_color_and_save_controls(right_box)


func _add_grid_controls(left_box: VBoxContainer) -> void:
	var v_row := HBoxContainer.new()
	v_row.add_theme_constant_override("separation", 6)
	left_box.add_child(v_row)
	var v_lbl := Label.new()
	v_lbl.text = "魂器:"
	v_row.add_child(v_lbl)
	_vessel_opt = OptionButton.new()
	_vessel_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vessel_opt.item_selected.connect(_select_vessel)
	v_row.add_child(_vessel_opt)
	var reload_btn := Button.new()
	reload_btn.text = "刷新资源"
	reload_btn.pressed.connect(reload_data)
	v_row.add_child(reload_btn)

	var s_row := HBoxContainer.new()
	s_row.add_theme_constant_override("separation", 6)
	left_box.add_child(s_row)
	var s_lbl := Label.new()
	s_lbl.text = "魂灵:"
	s_row.add_child(s_lbl)
	_soul_opt = OptionButton.new()
	_soul_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_soul_opt.item_selected.connect(_select_soul)
	s_row.add_child(_soul_opt)
	var place_btn := Button.new()
	place_btn.text = "+ 放入魂器"
	place_btn.pressed.connect(_on_place_selected_soul)
	s_row.add_child(place_btn)
	var fill_btn := Button.new()
	fill_btn.text = "随机填满"
	fill_btn.pressed.connect(_on_random_fill_vessel)
	s_row.add_child(fill_btn)
	var clear_btn := Button.new()
	clear_btn.text = "清空"
	clear_btn.pressed.connect(_clear_placed)
	s_row.add_child(clear_btn)

	_vessel_info_lbl = Label.new()
	_vessel_info_lbl.add_theme_color_override("font_color", SUB_COLOR)
	left_box.add_child(_vessel_info_lbl)


func _build_closeup(root_hbox: HBoxContainer) -> VBoxContainer:
	var mid_box := VBoxContainer.new()
	mid_box.custom_minimum_size = Vector2(260, 0)
	mid_box.add_theme_constant_override("separation", 8)
	root_hbox.add_child(mid_box)

	var m_title := Label.new()
	m_title.text = "单魂灵扫描线放大特写"
	m_title.add_theme_font_size_override("font_size", 15)
	m_title.add_theme_color_override("font_color", TITLE_COLOR)
	mid_box.add_child(m_title)

	var closeup_frame := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.11, 0.13, 0.17, 1.0)
	csb.border_color = PANEL_BORDER
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(6)
	csb.set_content_margin_all(14)
	closeup_frame.add_theme_stylebox_override("panel", csb)
	mid_box.add_child(closeup_frame)

	var cc := CenterContainer.new()
	cc.custom_minimum_size = Vector2(220, 220)
	closeup_frame.add_child(cc)

	_closeup_rect = TextureRect.new()
	_closeup_rect.custom_minimum_size = Vector2(180, 180)
	_closeup_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_closeup_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_closeup_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_closeup_rect.material = _closeup_mat
	cc.add_child(_closeup_rect)

	_closeup_name_lbl = Label.new()
	_closeup_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_closeup_name_lbl.add_theme_color_override("font_color", TITLE_COLOR)
	mid_box.add_child(_closeup_name_lbl)
	return mid_box


func _add_playback_controls(mid_box: VBoxContainer) -> void:
	var auto_chk := CheckButton.new()
	auto_chk.text = "按魂灵冷却自动扫光"
	auto_chk.button_pressed = true
	auto_chk.toggled.connect(func(on: bool) -> void: _auto_sweep = on)
	mid_box.add_child(auto_chk)

	var play_row := HBoxContainer.new()
	play_row.add_theme_constant_override("separation", 6)
	mid_box.add_child(play_row)
	var reset_p_btn := Button.new()
	reset_p_btn.text = "进度归零"
	reset_p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_p_btn.pressed.connect(func() -> void:
		_closeup_progress = 0.0
		_progress_slider.value = 0.0
		for item in _placed_items:
			item["progress"] = 0.0
			var m := item.get("mat") as ShaderMaterial
			if m != null:
				m.set_shader_parameter("progress", 0.0)
	)
	play_row.add_child(reset_p_btn)
	var toggle_freeze_btn := Button.new()
	toggle_freeze_btn.text = "切换冰冻"
	toggle_freeze_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle_freeze_btn.pressed.connect(func() -> void:
		_freeze_slider.value = 0.0 if _freeze_slider.value > 0.5 else 1.0
	)
	play_row.add_child(toggle_freeze_btn)

	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 4)
	mid_box.add_child(spd_row)
	for rate in [0.25, 0.5, 1.0, 2.0]:
		var b := Button.new()
		b.text = "%sx" % str(rate)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var r_val: float = rate
		b.pressed.connect(func() -> void: _time_scale = r_val)
		spd_row.add_child(b)


func _add_shader_sliders(right_box: VBoxContainer) -> void:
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
			_closeup_progress = v
			_apply_uniform_all("progress", v)
	)
	_progress_slider = p_pair[0]
	_progress_val = p_pair[1]

	var f_pair := _add_slider(
			right_box,
			"冰冻覆盖 freeze",
			WorkbenchTheme.NumericRange.new(0.0, 1.0, 0.02, 0.0),
		func(v: float) -> void:
			_apply_uniform_all("freeze", v)
	)
	_freeze_slider = f_pair[0]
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


func _add_color_and_save_controls(right_box: VBoxContainer) -> void:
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


func _current_vessel() -> SoulVesselData:
	if _selected_vessel_idx < 0 or _selected_vessel_idx >= _vessels.size():
		return null
	return _vessels[_selected_vessel_idx].get(
			"vessel",
			_vessels[_selected_vessel_idx].get("resource")
	) as SoulVesselData


func _current_soul() -> SoulData:
	if _selected_soul_idx < 0 or _selected_soul_idx >= _souls.size():
		return null
	return _souls[_selected_soul_idx].get("soul", _souls[_selected_soul_idx].get("resource")) as SoulData


func _soul_cooldown(soul: SoulData) -> float:
	if soul == null:
		return 3.0
	var cd := float(
			soul.base_attributes.get(SoulAttrKeys.COOLDOWN_MAX, soul.base_attributes.get("cooldown_max", 3.0))
	)
	return cd if cd > 0.1 else 3.0


func _select_vessel(idx: int) -> void:
	_selected_vessel_idx = idx
	_vessel_opt.select(idx)
	_clear_placed()
	_rebuild_vessel_grid()


func _select_soul(idx: int) -> void:
	_selected_soul_idx = idx
	_soul_opt.select(idx)
	var soul := _current_soul()
	if soul == null:
		return
	_closeup_rect.texture = soul.icon
	_closeup_name_lbl.text = "%s (%dx%d · CD %.1fs)" % [soul.item_name, soul.columns, soul.rows, _soul_cooldown(soul)]
	_load_tuner_from_soul(soul)


func _load_tuner_from_soul(soul: SoulData) -> void:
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
	_apply_all_tuner_params_to(_closeup_mat)


func _apply_all_tuner_params_to(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("enable", 1.0 if _enable_chk.button_pressed else 0.0)
	mat.set_shader_parameter("progress", _closeup_progress)
	mat.set_shader_parameter("freeze", _freeze_slider.value)
	mat.set_shader_parameter("band_width", _band_slider.value)
	mat.set_shader_parameter("intensity", _intensity_slider.value)
	mat.set_shader_parameter("line_color", _line_color_btn.color)
	mat.set_shader_parameter("freeze_color", _freeze_color_btn.color)


func _apply_uniform_all(param_name: String, val: Variant) -> void:
	if _closeup_mat != null:
		_closeup_mat.set_shader_parameter(param_name, val)
	for item in _placed_items:
		var m := item.get("mat") as ShaderMaterial
		if m != null:
			m.set_shader_parameter(param_name, val)


func _clear_placed() -> void:
	_placed_items.clear()
	_rebuild_vessel_grid()


func _rebuild_vessel_grid() -> void:
	for c in _grid_stage.get_children():
		c.queue_free()
	var vessel := _current_vessel()
	if vessel == null:
		return
	var cols := maxi(vessel.container_columns, 1)
	var rows := maxi(vessel.container_rows, 1)
	_vessel_info_lbl.text = "%s · 内部格子 %d 列 × %d 行 · 已放 %d 颗魂灵" % [vessel.item_name, cols, rows, _placed_items.size()]
	_grid_stage.custom_minimum_size = Vector2(cols * CELL_PX, rows * CELL_PX)

	for r in range(rows):
		for c in range(cols):
			var cell := Panel.new()
			cell.position = Vector2(c * CELL_PX, r * CELL_PX)
			cell.size = Vector2(CELL_PX - 2, CELL_PX - 2)
			var csb := StyleBoxFlat.new()
			csb.bg_color = Color(0.14, 0.17, 0.22, 0.90)
			csb.border_color = Color(0.32, 0.40, 0.52, 0.85)
			csb.set_border_width_all(1)
			csb.set_corner_radius_all(4)
			cell.add_theme_stylebox_override("panel", csb)
			_grid_stage.add_child(cell)

	for item in _placed_items:
		var soul := item.get("soul") as SoulData
		if soul == null:
			continue
		var gx := int(item.get("x", 0))
		var gy := int(item.get("y", 0))
		var sw := maxi(soul.columns, 1)
		var sh := maxi(soul.rows, 1)
		var mat := item.get("mat") as ShaderMaterial
		var holder := PanelContainer.new()
		holder.position = Vector2(gx * CELL_PX + 2, gy * CELL_PX + 2)
		holder.size = Vector2(sw * CELL_PX - 6, sh * CELL_PX - 6)
		var hsb := StyleBoxFlat.new()
		hsb.bg_color = Color(0.10, 0.14, 0.20, 0.95)
		hsb.border_color = Color(0.55, 0.82, 1.0, 0.90)
		hsb.set_border_width_all(1)
		hsb.set_corner_radius_all(4)
		holder.add_theme_stylebox_override("panel", hsb)
		_grid_stage.add_child(holder)

		var tex := TextureRect.new()
		tex.texture = soul.icon
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tex.material = mat
		holder.add_child(tex)


func _on_place_selected_soul() -> void:
	var soul := _current_soul()
	if soul == null:
		return
	if _try_place_soul(soul):
		_rebuild_vessel_grid()
		status_changed.emit("已放入魂灵：%s" % soul.item_name, false)
	else:
		status_changed.emit("魂器剩余空间不足，无法放入 %s (%dx%d)" % [soul.item_name, soul.columns, soul.rows], true)


func _on_random_fill_vessel() -> void:
	if _souls.is_empty():
		return
	_placed_items.clear()
	var pool := _souls.duplicate()
	pool.shuffle()
	var added: int = 0
	for s_entry in pool:
		var soul := s_entry.get("soul", s_entry.get("resource")) as SoulData
		if soul != null and _try_place_soul(soul):
			added += 1
	_rebuild_vessel_grid()
	status_changed.emit("已自动摆入 %d 颗魂灵进行同屏扫描线测试" % added, false)


func _try_place_soul(soul: SoulData) -> bool:
	var vessel := _current_vessel()
	if vessel == null or soul == null:
		return false
	var cols := maxi(vessel.container_columns, 1)
	var rows := maxi(vessel.container_rows, 1)
	var sw := maxi(soul.columns, 1)
	var sh := maxi(soul.rows, 1)
	for y in range(rows - sh + 1):
		for x in range(cols - sw + 1):
			if _can_fit(x, y, sw, sh):
				var mat := ShaderMaterial.new()
				mat.shader = SCANLINE_SHADER
				_apply_all_tuner_params_to(mat)
				_placed_items.append({
					"soul": soul,
					"x": x,
					"y": y,
					"w": sw,
					"h": sh,
					"cd": _soul_cooldown(soul),
					"progress": randf() * 0.4,
					"mat": mat,
				})
				return true
	return false


func _can_fit(x: int, y: int, w: int, h: int) -> bool:
	for item in _placed_items:
		var ix := int(item.get("x", 0))
		var iy := int(item.get("y", 0))
		var iw := int(item.get("w", 1))
		var ih := int(item.get("h", 1))
		if x < ix + iw and x + w > ix and y < iy + ih and y + h > iy:
			return false
	return true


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
	_freeze_slider.value = 0.0
	_enable_chk.button_pressed = true
	_apply_all_tuner_params_to(_closeup_mat)
	for item in _placed_items:
		_apply_all_tuner_params_to(item.get("mat") as ShaderMaterial)
	status_changed.emit("已还原扫描线默认 Shader 参数", false)


func select_vessel_by_folder(folder: String) -> void:
	if folder.is_empty():
		return
	for i in range(_vessels.size()):
		if String(_vessels[i].get("folder", "")) == folder:
			_select_vessel(i)
			return
