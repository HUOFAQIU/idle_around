class_name WorkbenchFxSpiritDebugger
extends RefCounted

const StudioStage := preload("res://engine_tools/workbench/workbench_stage.gd")
const SoulStudioIO := preload("res://engine_tools/workbench/soul/soul_studio_io.gd")

const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)
const STYLE_SPECS := [
	[FxSpiritsPool.Style.MELEE, "近战扑击 (MELEE)"],
	[FxSpiritsPool.Style.AOE, "范围砸地 (AOE)"],
	[FxSpiritsPool.Style.RANGED, "远程出手 (RANGED)"],
	[FxSpiritsPool.Style.SELF, "环绕辅助 (SELF)"],
]
const MESH_PRESETS := [
	["按魂灵自动", ""],
	["默认幽灵虚影", "__default__"],
	["狼 (wolf.res)", FxSpiritsPool.MESH_WOLF_PATH],
	["石头人 (brute.res)", FxSpiritsPool.MESH_BRUTE_PATH],
	["毒蛇 (snake.res)", FxSpiritsPool.MESH_SNAKE_PATH],
	["鼠 (rat.res)", FxSpiritsPool.MESH_RAT_PATH],
]

var _stage: StudioStage
var _on_status: Callable
var _on_trigger_registered: Callable

var _soul_entries: Array[Dictionary] = []
var _soul_opt: OptionButton
var _style_opt: OptionButton
var _mesh_opt: OptionButton
var _color_btn: ColorPickerButton
var _scale_slider: HSlider
var _scale_val_lbl: Label
var _dist_slider: HSlider
var _dist_val_lbl: Label
var _save_btn: Button

var _mesh_cache: Dictionary = {}
var _syncing: bool = false


func setup(stage: StudioStage, on_status: Callable, on_trigger_registered: Callable) -> void:
	_stage = stage
	_on_status = on_status
	_on_trigger_registered = on_trigger_registered
	_soul_entries = SoulStudioIO.scan_souls()


func build_left_section(parent: VBoxContainer) -> void:
	parent.add_child(HSeparator.new())

	var title := Label.new()
	title.text = "魂灵 3D 攻击特效"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	parent.add_child(title)

	var soul_row := HBoxContainer.new()
	soul_row.add_theme_constant_override("separation", 6)
	var soul_lbl := Label.new()
	soul_lbl.text = "魂灵"
	soul_lbl.custom_minimum_size = Vector2(40, 0)
	soul_lbl.add_theme_color_override("font_color", SUB_COLOR)
	soul_row.add_child(soul_lbl)
	_soul_opt = OptionButton.new()
	_soul_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_soul_opt.add_item("默认灵影（无魂灵）", 0)
	for i in _soul_entries.size():
		var soul := _soul_entries[i].get("soul") as SoulData
		var label := soul.item_name if soul != null and not soul.item_name.is_empty() else String(_soul_entries[i].get("folder", ""))
		_soul_opt.add_item(label, i + 1)
	_soul_opt.item_selected.connect(_on_soul_selected)
	soul_row.add_child(_soul_opt)
	parent.add_child(soul_row)

	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 6)
	var style_lbl := Label.new()
	style_lbl.text = "动作"
	style_lbl.custom_minimum_size = Vector2(40, 0)
	style_lbl.add_theme_color_override("font_color", SUB_COLOR)
	style_row.add_child(style_lbl)
	_style_opt = OptionButton.new()
	_style_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in STYLE_SPECS.size():
		_style_opt.add_item(String(STYLE_SPECS[i][1]), i)
	style_row.add_child(_style_opt)
	parent.add_child(style_row)

	var mesh_row := HBoxContainer.new()
	mesh_row.add_theme_constant_override("separation", 6)
	var mesh_lbl := Label.new()
	mesh_lbl.text = "模型"
	mesh_lbl.custom_minimum_size = Vector2(40, 0)
	mesh_lbl.add_theme_color_override("font_color", SUB_COLOR)
	mesh_row.add_child(mesh_lbl)
	_mesh_opt = OptionButton.new()
	_mesh_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in MESH_PRESETS.size():
		_mesh_opt.add_item(String(MESH_PRESETS[i][0]), i)
	mesh_row.add_child(_mesh_opt)
	parent.add_child(mesh_row)

	var play_btn := Button.new()
	play_btn.text = "释放魂灵攻击特效 [F]"
	play_btn.pressed.connect(trigger_current)
	parent.add_child(play_btn)


func build_right_section(parent: VBoxContainer) -> void:
	parent.add_child(HSeparator.new())

	var title := Label.new()
	title.text = "魂灵 3D 灵体调参"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	parent.add_child(title)

	var col_row := HBoxContainer.new()
	col_row.add_theme_constant_override("separation", 6)
	var c_lbl := Label.new()
	c_lbl.text = "灵体主色"
	c_lbl.custom_minimum_size = Vector2(64, 0)
	c_lbl.add_theme_color_override("font_color", SUB_COLOR)
	col_row.add_child(c_lbl)
	_color_btn = ColorPickerButton.new()
	_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_color_btn.custom_minimum_size = Vector2(0, 24)
	_color_btn.color = FxSpiritsPool.DEFAULT_COLOR
	_color_btn.color_changed.connect(_on_color_changed)
	col_row.add_child(_color_btn)
	parent.add_child(col_row)

	var sc_row := HBoxContainer.new()
	sc_row.add_theme_constant_override("separation", 6)
	var sc_lbl := Label.new()
	sc_lbl.text = "缩放倍率"
	sc_lbl.custom_minimum_size = Vector2(64, 0)
	sc_lbl.add_theme_color_override("font_color", SUB_COLOR)
	sc_row.add_child(sc_lbl)
	_scale_slider = HSlider.new()
	_scale_slider.min_value = 0.4
	_scale_slider.max_value = 3.5
	_scale_slider.step = 0.05
	_scale_slider.value = 1.35
	_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_slider.value_changed.connect(_on_scale_changed)
	sc_row.add_child(_scale_slider)
	_scale_val_lbl = Label.new()
	_scale_val_lbl.custom_minimum_size = Vector2(42, 0)
	_scale_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_scale_val_lbl.text = "1.35"
	sc_row.add_child(_scale_val_lbl)
	parent.add_child(sc_row)

	var dist_row := HBoxContainer.new()
	dist_row.add_theme_constant_override("separation", 6)
	var d_lbl := Label.new()
	d_lbl.text = "目标距离"
	d_lbl.custom_minimum_size = Vector2(64, 0)
	d_lbl.add_theme_color_override("font_color", SUB_COLOR)
	dist_row.add_child(d_lbl)
	_dist_slider = HSlider.new()
	_dist_slider.min_value = 1.4
	_dist_slider.max_value = 8.0
	_dist_slider.step = 0.2
	_dist_slider.value = 2.8
	_dist_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dist_slider.value_changed.connect(_on_dist_changed)
	dist_row.add_child(_dist_slider)
	_dist_val_lbl = Label.new()
	_dist_val_lbl.custom_minimum_size = Vector2(42, 0)
	_dist_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dist_val_lbl.text = "2.8m"
	dist_row.add_child(_dist_val_lbl)
	parent.add_child(dist_row)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	_save_btn = Button.new()
	_save_btn.text = "保存到魂灵 .tres"
	_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_btn.pressed.connect(_save_current_soul)
	btn_row.add_child(_save_btn)
	var reset_btn := Button.new()
	reset_btn.text = "还原默认"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.pressed.connect(_reset_current)
	btn_row.add_child(reset_btn)
	parent.add_child(btn_row)

	if not _soul_entries.is_empty():
		var init_idx := 1
		for i in _soul_entries.size():
			if String(_soul_entries[i].get("folder", "")) == "kong_lang":
				init_idx = i + 1
				break
		_soul_opt.select(init_idx)
		_on_soul_selected(init_idx)
	else:
		_sync_tuner_from_soul(null)


func trigger_current() -> void:
	if _stage == null:
		return
	if _on_trigger_registered.is_valid():
		_on_trigger_registered.call(trigger_current)
	var soul := _current_soul()
	var style_idx := clampi(_style_opt.selected if _style_opt != null else 0, 0, STYLE_SPECS.size() - 1)
	var style: FxSpiritsPool.Style = STYLE_SPECS[style_idx][0]
	var mesh_idx := clampi(_mesh_opt.selected if _mesh_opt != null else 0, 0, MESH_PRESETS.size() - 1)
	var mesh_key := String(MESH_PRESETS[mesh_idx][1])
	var use_default := mesh_key == "__default__"
	var mesh_override: Mesh = null
	if not mesh_key.is_empty() and not use_default:
		mesh_override = _load_mesh(mesh_key)
	var col := _color_btn.color if _color_btn != null else FxSpiritsPool.DEFAULT_COLOR
	var sc := _scale_slider.value if _scale_slider != null else 1.35
	var disp := _stage.trigger_spirit_demo(soul, style, col, sc, mesh_override, use_default)
	if _on_status.is_valid():
		_on_status.call("已触发魂灵特效：%s（%s）" % [disp, String(STYLE_SPECS[style_idx][1])], false)


func _current_entry() -> Dictionary:
	if _soul_opt == null or _soul_opt.selected <= 0:
		return {}
	var idx := _soul_opt.selected - 1
	if idx < 0 or idx >= _soul_entries.size():
		return {}
	return _soul_entries[idx]


func _current_soul() -> SoulData:
	var entry := _current_entry()
	return entry.get("soul") as SoulData if not entry.is_empty() else null


func _on_soul_selected(_idx: int) -> void:
	var soul := _current_soul()
	_sync_tuner_from_soul(soul)


func _sync_tuner_from_soul(soul: SoulData) -> void:
	_syncing = true
	if _color_btn != null:
		_color_btn.color = FxSpiritsPool.resolve_color_for_soul(soul)
	var sc := soul.spirit_scale if soul != null else 1.35
	if _scale_slider != null:
		_scale_slider.set_value_no_signal(sc)
	if _scale_val_lbl != null:
		_scale_val_lbl.text = "%.2f" % sc
	if _style_opt != null:
		_style_opt.select(_infer_style_index(soul))
	if _save_btn != null:
		_save_btn.disabled = soul == null
	_syncing = false


func _on_color_changed(col: Color) -> void:
	if _syncing:
		return
	var soul := _current_soul()
	if soul != null:
		soul.spirit_color = col


func _on_scale_changed(v: float) -> void:
	if _scale_val_lbl != null:
		_scale_val_lbl.text = "%.2f" % v
	if _syncing:
		return
	var soul := _current_soul()
	if soul != null:
		soul.spirit_scale = v


func _on_dist_changed(v: float) -> void:
	if _dist_val_lbl != null:
		_dist_val_lbl.text = "%.1fm" % v
	if _stage != null:
		_stage.set_dummy_distance(v)


func _save_current_soul() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var res := SoulStudioIO.save_soul_entry(entry)
	if _on_status.is_valid():
		if bool(res.get("ok", false)):
			var soul := entry.get("soul") as SoulData
			var nm := soul.item_name if soul != null else String(entry.get("folder", ""))
			_on_status.call("已保存魂灵灵体参数：%s" % nm, false)
		else:
			_on_status.call(String(res.get("error", "保存失败")), true)


func _reset_current() -> void:
	var soul := _current_soul()
	if soul != null:
		soul.spirit_color = FxSpiritsPool.DEFAULT_COLOR
		soul.spirit_scale = 1.35
	if _mesh_opt != null:
		_mesh_opt.select(0)
	if _dist_slider != null:
		_dist_slider.value = 2.8
	_sync_tuner_from_soul(soul)
	trigger_current()


func _infer_style_index(soul: SoulData) -> int:
	if soul == null:
		return 0
	for ab in soul.abilities:
		if ab == null:
			continue
		for act in ab.actions:
			if act == null:
				continue
			if act.is_soul_verb() or act.unit_target_mode == SoulAction.UnitTargetMode.SELF:
				return 3
			if act.projectile_speed > 0.0:
				return 2
			if act.unit_target_mode == SoulAction.UnitTargetMode.ALL_ENEMIES:
				return 1
			return 0
	return 0


func _load_mesh(path: String) -> Mesh:
	if _mesh_cache.has(path):
		return _mesh_cache[path] as Mesh
	var m := load(path) as Mesh if ResourceLoader.exists(path) else null
	_mesh_cache[path] = m
	return m
