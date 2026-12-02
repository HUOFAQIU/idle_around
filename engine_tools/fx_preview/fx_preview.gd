class_name FxPreview
extends Control

const ARENA_SCENE: PackedScene = preload("res://windows/Battle/scenes/battle_arena.tscn")
const SLIME_GREEN_DATA: MonsterData = preload("res://base_mods/core/monsters/green_slime/green_slime_monster.tres")
const SLIME_BLUE_DATA: MonsterData = preload("res://base_mods/core/monsters/blue_slime/blue_slime_monster.tres")
const PANEL_BG := Color(0.08, 0.10, 0.13, 0.86)
const PANEL_BORDER := Color(0.32, 0.38, 0.46, 0.90)
const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const HINT_COLOR := Color(0.72, 0.78, 0.85, 1.0)
const SHATTER_COLOR := Color(0.42, 0.82, 0.45, 1.0)
const LOOT_NORMAL := Color(0.55, 2.15, 1.95, 0.92)
const LOOT_BOSS := Color(2.20, 0.95, 2.60, 0.96)
const DUMMY_OFFSETS: Array[Vector2] = [
	Vector2(2.4, 0.6),
	Vector2(-2.2, 1.4),
	Vector2(1.2, -2.5),
	Vector2(-1.8, -2.1),
	Vector2(0.2, 2.8),
]

var _view: BattleView3D
var _fx := BattleFxPool.new()
var _sfx := BattleSfxPool.new()

var _characters: Array[CharacterDefinition] = []
var _selected_char_idx: int = 0
var _anim_mode: int = 0
var _time_scale_val: float = 1.0
var _auto_loop: bool = false
var _loop_timer: float = 0.0
var _last_action: Callable
var _active_cue_tag: String = ""
var _slash_dir: float = 1.0
var _shake_mag: float = 0.0
var _view_h_override: float = BattleView3D.BASE_VIEW_H
var _grass_on: bool = true
var _syncing_tuner: bool = false

var _player_mmi: MultiMeshInstance3D
var _player_mm: MultiMesh
var _player_buf := PackedFloat32Array()
var _player_scale: float = 1.68
var _player_phase: float = 0.0
var _player_swing: float = 0.0

var _dummy_mmi: MultiMeshInstance3D
var _dummy_mm: MultiMesh
var _dummy_buf := PackedFloat32Array()
var _dummy_flashes: Array[float] = []
var _dummy_pos3: Array[Vector3] = []

var _status_label: Label
var _weather_btn: Button
var _tuner_title: Label
var _cue_color_btn: ColorPickerButton
var _spark_color_btn: ColorPickerButton
var _cue_sliders: Dictionary = {}
var _cue_value_labels: Dictionary = {}
var _cue_defaults: Dictionary = {}
var _shader_entries: Array[Dictionary] = []


func _ready() -> void:
	_setup_arena()
	_setup_units()
	_build_left_ui()
	_build_right_tuner_ui()
	_apply_character(_default_character_index())
	_load_cue_into_tuner("Cue.Combat.GroundSlam")


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	var rdt := delta
	if _shake_mag > 0.001:
		_shake_mag = maxf(0.0, _shake_mag - rdt * 1.8)
		var ofs := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_mag
		_view.set_camera_shake(ofs)
	else:
		_view.set_camera_shake(Vector2.ZERO)

	_step_units(rdt)
	_fx.step(rdt, _view.height_at)
	_view.step_visuals(rdt, false)
	if not is_equal_approx(_view_h_override, BattleView3D.BASE_VIEW_H):
		_view._rig.update_ortho_camera(_view_h_override, Vector3(0.0, 0.25, 0.0), _view._shake_offset)

	if _auto_loop and _last_action.is_valid():
		_loop_timer += rdt
		if _loop_timer >= 0.9:
			_loop_timer = 0.0
			_last_action.call()


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
		_view_h_override = clampf(_view_h_override * 0.9, 8.0, 34.0)
	elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_view_h_override = clampf(_view_h_override * 1.1, 8.0, 34.0)


func _setup_arena() -> void:
	var arena := ARENA_SCENE.instantiate() as Control
	arena.set_script(null)
	arena.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for child in arena.get_children():
		if child.name != "BattleView3D":
			arena.remove_child(child)
			child.free()
	var view_node := arena.get_node("BattleView3D") as BattleView3D
	var sim_node := view_node.get_node_or_null("SubViewport/World/BattleSim")
	if sim_node != null:
		sim_node.get_parent().remove_child(sim_node)
		sim_node.free()
	add_child(arena)
	_view = view_node
	_view.initialize()
	_view.sync_active(true)
	_fx.init(_view.get_world_root())
	_sfx.init(self)


func _setup_units() -> void:
	var world := _view.get_world_root()
	var unit_mat := _view.get_unit_material()

	_player_mm = MultiMesh.new()
	_player_mm.transform_format = MultiMesh.TRANSFORM_3D
	_player_mm.use_custom_data = true
	_player_mm.instance_count = 1
	_player_mm.visible_instance_count = 1
	_player_buf.resize(16)
	_player_mmi = MultiMeshInstance3D.new()
	_player_mmi.name = "PreviewPlayer"
	_player_mmi.multimesh = _player_mm
	_player_mmi.material_override = unit_mat
	_player_mmi.extra_cull_margin = 16384.0
	world.add_child(_player_mmi)

	var dummy_mesh := SLIME_GREEN_DATA.mesh_3d if SLIME_GREEN_DATA != null else SLIME_BLUE_DATA.mesh_3d
	_dummy_mm = MultiMesh.new()
	_dummy_mm.transform_format = MultiMesh.TRANSFORM_3D
	_dummy_mm.use_custom_data = true
	_dummy_mm.mesh = dummy_mesh
	_dummy_mm.instance_count = DUMMY_OFFSETS.size()
	_dummy_mm.visible_instance_count = DUMMY_OFFSETS.size()
	_dummy_buf.resize(DUMMY_OFFSETS.size() * 16)
	_dummy_mmi = MultiMeshInstance3D.new()
	_dummy_mmi.name = "PreviewDummies"
	_dummy_mmi.multimesh = _dummy_mm
	_dummy_mmi.material_override = unit_mat
	_dummy_mmi.extra_cull_margin = 16384.0
	world.add_child(_dummy_mmi)

	_dummy_flashes.clear()
	_dummy_pos3.clear()
	for ofs in DUMMY_OFFSETS:
		var y := _view.height_at(ofs.x, ofs.y)
		_dummy_pos3.append(Vector3(ofs.x, y, ofs.y))
		_dummy_flashes.append(0.0)


func _default_character_index() -> int:
	_characters = CharacterCatalog.all()
	for i in _characters.size():
		if _characters[i].id == &"rabbit":
			return i
	return 0


func _apply_character(index: int) -> void:
	if _characters.is_empty():
		return
	_selected_char_idx = clampi(index, 0, _characters.size() - 1)
	var def := _characters[_selected_char_idx]
	if def.profile != null:
		_player_mm.mesh = def.profile.mesh_3d
		_player_scale = def.profile.visual_scale
	var is_lamp := def.id == &"small_coal_lamp"
	var py := _view.height_at(0.0, 0.0)
	_view.set_player_lamp_state(Vector3(0.0, py, 0.0), is_lamp, is_lamp)


func _step_units(dt: float) -> void:
	var mv := 1.0 if _anim_mode == 1 else 0.0
	_player_phase += dt * (7.5 if mv > 0.5 else 2.2)
	if _anim_mode == 2 and _player_swing <= 0.01:
		_player_swing = 1.0
	if _player_swing > 0.0:
		_player_swing = maxf(0.0, _player_swing - dt * 2.8)

	var py := _view.height_at(0.0, 0.0)
	var sc := _player_scale
	_player_buf[0] = sc; _player_buf[1] = 0.0; _player_buf[2] = 0.0; _player_buf[3] = 0.0
	_player_buf[4] = 0.0; _player_buf[5] = sc; _player_buf[6] = 0.0; _player_buf[7] = py
	_player_buf[8] = 0.0; _player_buf[9] = 0.0; _player_buf[10] = sc; _player_buf[11] = 0.0
	_player_buf[12] = _player_phase; _player_buf[13] = _player_swing; _player_buf[14] = 0.0; _player_buf[15] = mv
	_player_mm.buffer = _player_buf

	var dsc := SLIME_GREEN_DATA.visual_scale if SLIME_GREEN_DATA != null else 1.0
	var trample: Array[Vector4] = [Vector4(0.0, py, 0.0, 0.72)]
	for i in _dummy_pos3.size():
		_dummy_flashes[i] = maxf(0.0, _dummy_flashes[i] - dt * 3.5)
		var p := _dummy_pos3[i]
		trample.append(Vector4(p.x, p.y, p.z, 0.55))
		var off := i * 16
		_dummy_buf[off] = dsc; _dummy_buf[off + 1] = 0.0; _dummy_buf[off + 2] = 0.0; _dummy_buf[off + 3] = p.x
		_dummy_buf[off + 4] = 0.0; _dummy_buf[off + 5] = dsc; _dummy_buf[off + 6] = 0.0; _dummy_buf[off + 7] = p.y
		_dummy_buf[off + 8] = 0.0; _dummy_buf[off + 9] = 0.0; _dummy_buf[off + 10] = dsc; _dummy_buf[off + 11] = p.z
		_dummy_buf[off + 12] = _player_phase + float(i) * 1.1
		_dummy_buf[off + 13] = 0.0
		_dummy_buf[off + 14] = _dummy_flashes[i]
		_dummy_buf[off + 15] = 0.0
	_dummy_mm.buffer = _dummy_buf
	_view.set_trample_targets(trample)


func _make_panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	return sb


func _build_left_ui() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(14.0, 14.0)
	panel.custom_minimum_size = Vector2(256.0, 0.0)
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "实战特效调试器（滚轮缩放）"
	title.add_theme_color_override("font_color", TITLE_COLOR)
	vbox.add_child(title)

	var char_row := HBoxContainer.new()
	var char_lbl := Label.new()
	char_lbl.text = "角色"
	char_row.add_child(char_lbl)
	var char_opt := OptionButton.new()
	char_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_characters = CharacterCatalog.all()
	for ch in _characters:
		char_opt.add_item(ch.display_name)
	char_opt.selected = _default_character_index()
	char_opt.item_selected.connect(_apply_character)
	char_row.add_child(char_opt)
	vbox.add_child(char_row)

	var anim_row := HBoxContainer.new()
	var anim_lbl := Label.new()
	anim_lbl.text = "动作"
	anim_row.add_child(anim_lbl)
	var anim_opt := OptionButton.new()
	anim_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	anim_opt.add_item("待机")
	anim_opt.add_item("移动")
	anim_opt.add_item("循环挥砍")
	anim_opt.item_selected.connect(func(idx: int) -> void: _anim_mode = idx)
	anim_row.add_child(anim_opt)
	vbox.add_child(anim_row)

	var speed_row := HBoxContainer.new()
	var speed_lbl := Label.new()
	speed_lbl.text = "倍速"
	speed_row.add_child(speed_lbl)
	var speed_opt := OptionButton.new()
	speed_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var speeds: Array[float] = [1.0, 0.5, 0.25, 0.1]
	for sp in speeds:
		speed_opt.add_item(str(sp) + "x")
	speed_opt.item_selected.connect(func(idx: int) -> void:
		_time_scale_val = speeds[idx]
		Engine.time_scale = _time_scale_val
	)
	speed_row.add_child(speed_opt)
	vbox.add_child(speed_row)

	var toggle_row := HBoxContainer.new()
	var loop_btn := CheckButton.new()
	loop_btn.text = "循环播放"
	loop_btn.toggled.connect(func(on: bool) -> void:
		_auto_loop = on
		_loop_timer = 0.0
	)
	toggle_row.add_child(loop_btn)
	var grass_btn := CheckButton.new()
	grass_btn.text = "草地"
	grass_btn.button_pressed = true
	grass_btn.toggled.connect(_on_toggle_grass)
	toggle_row.add_child(grass_btn)
	vbox.add_child(toggle_row)

	_weather_btn = Button.new()
	_weather_btn.text = "切换天气"
	_weather_btn.pressed.connect(func() -> void:
		_view.cycle_weather()
		_weather_btn.text = "天气：%s" % _view.get_weather_label()
	)
	vbox.add_child(_weather_btn)

	var cue_title := Label.new()
	cue_title.text = "Cue 特效触发"
	cue_title.add_theme_color_override("font_color", TITLE_COLOR)
	vbox.add_child(cue_title)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(grid)

	BattleCuePresets.reload()
	_cue_defaults.clear()
	for opt in BattleCuePresets.hit_cue_options():
		var tag := String(opt.get("tag", ""))
		if tag.is_empty():
			continue
		var cue_def := BattleCuePresets.get_def(tag)
		if cue_def == null:
			continue
		_snapshot_cue_defaults(tag, cue_def)
		var btn := Button.new()
		btn.text = cue_def.display_name if not cue_def.display_name.is_empty() else tag
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_trigger_cue.bind(tag))
		grid.add_child(btn)

	var extra_row := HBoxContainer.new()
	var shatter_btn := Button.new()
	shatter_btn.text = "击杀爆散"
	shatter_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shatter_btn.pressed.connect(_trigger_shatter)
	extra_row.add_child(shatter_btn)
	var loot_btn := Button.new()
	loot_btn.text = "掉落光柱"
	loot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loot_btn.pressed.connect(_trigger_loot)
	extra_row.add_child(loot_btn)
	vbox.add_child(extra_row)

	_status_label = Label.new()
	_status_label.text = "点左侧特效，在右侧实时调参"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", HINT_COLOR)
	vbox.add_child(_status_label)


func _snapshot_cue_defaults(tag: String, cue_def: BattleCueDef) -> void:
	_cue_defaults[tag] = {
		"color": cue_def.color,
		"spark_color": cue_def.spark_color,
		"radius": cue_def.radius,
		"duration": cue_def.duration,
		"rise": cue_def.rise,
		"spark_count": cue_def.spark_count,
		"spark_speed": cue_def.spark_speed,
		"shake_amount": cue_def.shake_amount,
		"sfx_volume": cue_def.sfx_volume,
	}


func _build_right_tuner_ui() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -304.0
	panel.offset_top = 14.0
	panel.offset_right = -14.0
	panel.custom_minimum_size = Vector2(290.0, 0.0)
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(vbox)

	_tuner_title = Label.new()
	_tuner_title.text = "Cue 实时调参"
	_tuner_title.add_theme_color_override("font_color", TITLE_COLOR)
	vbox.add_child(_tuner_title)

	var col_row := HBoxContainer.new()
	var c1_lbl := Label.new()
	c1_lbl.text = "主色"
	col_row.add_child(c1_lbl)
	_cue_color_btn = ColorPickerButton.new()
	_cue_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cue_color_btn.custom_minimum_size = Vector2(0.0, 24.0)
	_cue_color_btn.color_changed.connect(func(c: Color) -> void: _set_cue_field("color", c))
	col_row.add_child(_cue_color_btn)
	var c2_lbl := Label.new()
	c2_lbl.text = "火花"
	col_row.add_child(c2_lbl)
	_spark_color_btn = ColorPickerButton.new()
	_spark_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spark_color_btn.custom_minimum_size = Vector2(0.0, 24.0)
	_spark_color_btn.color_changed.connect(func(c: Color) -> void: _set_cue_field("spark_color", c))
	col_row.add_child(_spark_color_btn)
	vbox.add_child(col_row)

	_add_cue_slider(vbox, "radius", "半径", 0.3, 12.0, 0.1)
	_add_cue_slider(vbox, "duration", "时长", 0.08, 2.0, 0.02)
	_add_cue_slider(vbox, "rise", "抬升", 0.0, 2.0, 0.02)
	_add_cue_slider(vbox, "spark_count", "火花数", 0.0, 32.0, 1.0)
	_add_cue_slider(vbox, "spark_speed", "火花速", 0.5, 12.0, 0.1)
	_add_cue_slider(vbox, "shake_amount", "震屏", 0.0, 1.0, 0.02)
	_add_cue_slider(vbox, "sfx_volume", "音量", 0.0, 1.0, 0.02)

	var cue_btn_row := HBoxContainer.new()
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
	vbox.add_child(cue_btn_row)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	var sh_title := Label.new()
	sh_title.text = "2D 特效 Shader 参数"
	sh_title.add_theme_color_override("font_color", TITLE_COLOR)
	vbox.add_child(sh_title)

	_shader_entries.clear()
	_add_shader_slider(vbox, _fx.get_ring_material(), "u_width_scale", "环宽", 0.3, 2.5, 0.05, 1.0)
	_add_shader_slider(vbox, _fx.get_ring_material(), "u_wobble", "环波纹", 0.0, 2.0, 0.05, 0.6)
	_add_shader_slider(vbox, _fx.get_ring_material(), "u_softness", "环柔边", 0.25, 2.5, 0.05, 1.0)
	_add_shader_slider(vbox, _fx.get_spark_material(), "u_star_sharp", "星芒度", 0.0, 1.0, 0.05, 0.45)
	_add_shader_slider(vbox, _fx.get_spark_material(), "u_softness", "火花柔边", 0.35, 2.5, 0.05, 1.0)
	_add_shader_slider(vbox, _fx.get_slash_material(), "u_width_scale", "刀光宽", 0.3, 2.2, 0.05, 1.0)
	_add_shader_slider(vbox, _fx.get_slash_material(), "u_glow", "刀光辉光", 0.0, 2.0, 0.05, 1.0)
	_add_shader_slider(vbox, _fx.get_puff_material(), "u_softness", "烟尘柔边", 0.35, 2.2, 0.05, 1.0)

	var reset_sh_btn := Button.new()
	reset_sh_btn.text = "还原 Shader 参数"
	reset_sh_btn.pressed.connect(_reset_shader_params)
	vbox.add_child(reset_sh_btn)


func _add_cue_slider(
	parent: VBoxContainer,
	field: String,
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float
) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(56.0, 0.0)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sl)
	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(40.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val_lbl)
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%d" % int(round(v)) if step_v >= 1.0 else "%.2f" % v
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
	min_v: float,
	max_v: float,
	step_v: float,
	default_v: float
) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(56.0, 0.0)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = default_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sl)
	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(40.0, 0.0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.text = "%.2f" % default_v
	row.add_child(val_lbl)
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.2f" % v
		if mat != null:
			mat.set_shader_parameter(uniform_name, v)
	)
	if mat != null:
		mat.set_shader_parameter(uniform_name, default_v)
	_shader_entries.append({
		"mat": mat,
		"uniform": uniform_name,
		"slider": sl,
		"label": val_lbl,
		"default": default_v,
	})
	parent.add_child(row)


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
	_status_label.text = "已还原所有 2D Shader 参数"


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
	_set_slider_synced("shake_amount", cue_def.shake_amount, false)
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
	cue_def.set(field, val)


func _save_active_cue() -> void:
	if _active_cue_tag.is_empty():
		return
	var cue_def := BattleCuePresets.get_def(_active_cue_tag)
	if cue_def == null or cue_def.resource_path.is_empty():
		_status_label.text = "保存失败：当前 Cue 无资源路径"
		return
	var err := ResourceSaver.save(cue_def, cue_def.resource_path)
	if err == OK:
		_snapshot_cue_defaults(_active_cue_tag, cue_def)
		_status_label.text = "已保存：%s" % cue_def.resource_path.get_file()
	else:
		_status_label.text = "保存失败（错误码 %d）" % err


func _reset_active_cue() -> void:
	if _active_cue_tag.is_empty():
		return
	var cur := BattleCuePresets.get_def(_active_cue_tag)
	if cur == null:
		return
	var snap: Dictionary = _cue_defaults.get(_active_cue_tag, {})
	if not snap.is_empty():
		cur.color = snap["color"] as Color
		cur.spark_color = snap["spark_color"] as Color
		cur.radius = float(snap["radius"])
		cur.duration = float(snap["duration"])
		cur.rise = float(snap["rise"])
		cur.spark_count = int(snap["spark_count"])
		cur.spark_speed = float(snap["spark_speed"])
		cur.shake_amount = float(snap["shake_amount"])
		cur.sfx_volume = float(snap["sfx_volume"])
	elif not cur.resource_path.is_empty():
		var fresh := ResourceLoader.load(cur.resource_path, "", ResourceLoader.CACHE_MODE_IGNORE) as BattleCueDef
		if fresh != null:
			cur.color = fresh.color
			cur.spark_color = fresh.spark_color
			cur.radius = fresh.radius
			cur.duration = fresh.duration
			cur.rise = fresh.rise
			cur.spark_count = fresh.spark_count
			cur.spark_speed = fresh.spark_speed
			cur.shake_amount = fresh.shake_amount
			cur.sfx_volume = fresh.sfx_volume
	_load_cue_into_tuner(_active_cue_tag)
	_trigger_cue(_active_cue_tag)
	_status_label.text = "已还原：%s" % cur.display_name


func _on_toggle_grass(enabled: bool) -> void:
	_grass_on = enabled
	_view._grass_sys.configure(
		_grass_on,
		_view.grass_spacing,
		_view.grass_blade_size,
		_view.dirt_clearing_radius,
		_view.height_at
	)


func _trigger_cue(tag: String) -> void:
	_last_action = _trigger_cue.bind(tag)
	_loop_timer = 0.0
	_load_cue_into_tuner(tag)
	var cue_def := BattleCuePresets.get_def(tag)
	if cue_def == null:
		return
	var origin3 := Vector3(0.0, _view.height_at(0.0, 0.0), 0.0)
	var target_pos := _dummy_pos3[0]
	var hit_pos := target_pos + Vector3(0.0, 0.65, 0.0)
	_player_swing = 1.0
	match cue_def.kind:
		BattleCueDef.Kind.CLAW_SLASH:
			_slash_dir = -_slash_dir
			_fx.spawn_claw_slash(hit_pos, _slash_dir, 1.75)
			_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
			_dummy_flashes[0] = 0.9
		BattleCueDef.Kind.GROUND_SLAM:
			_fx.spawn_ground_slam(origin3, cue_def.radius)
			for i in _dummy_pos3.size():
				var hp := _dummy_pos3[i] + Vector3(0.0, 0.65, 0.0)
				_fx.spawn_sparks(hp, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
				_dummy_flashes[i] = 0.9
		BattleCueDef.Kind.LIGHTNING_BOLT:
			var cast_pos := origin3 + Vector3(0.0, 1.15, 0.0)
			for i in mini(3, _dummy_pos3.size()):
				var hp := _dummy_pos3[i] + Vector3(0.0, 0.65, 0.0)
				_fx.spawn_bolt(cast_pos, hp, cue_def.color, cue_def.duration)
				_fx.spawn_sparks(hp, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
				_dummy_flashes[i] = 0.9
		BattleCueDef.Kind.RING_PARTICLES:
			var ring_pos := origin3 if tag == "Cue.Status.Heal" or tag == "Cue.Status.Shield" else target_pos
			var ring_hit := ring_pos + Vector3(0.0, 0.65, 0.0)
			_fx.spawn_ring(ring_pos, cue_def.color, cue_def.radius, cue_def.duration, 0.16, cue_def.rise)
			_fx.spawn_status_particles(ring_hit, cue_def.spark_count, cue_def.color, 1.9)
			if ring_pos == target_pos:
				_dummy_flashes[0] = 0.85
	if not cue_def.sfx_name.is_empty():
		_sfx.play(cue_def.sfx_name, cue_def.sfx_volume)
	if cue_def.shake_amount > 0.0:
		_shake_mag = minf(_shake_mag + cue_def.shake_amount, cue_def.shake_cap)
	_status_label.text = "已触发：%s" % cue_def.display_name


func _trigger_shatter() -> void:
	_last_action = _trigger_shatter
	_loop_timer = 0.0
	for i in mini(3, _dummy_pos3.size()):
		var p := _dummy_pos3[i]
		var knock := Vector3(p.x, 0.0, p.z).normalized() * 2.8
		_fx.spawn_shatter(p, 1.0, SHATTER_COLOR, knock)
		_dummy_flashes[i] = 0.95
	_sfx.play("kill", 0.42)
	_shake_mag = minf(_shake_mag + 0.12, 0.35)
	_status_label.text = "已触发：击杀爆散"


func _trigger_loot() -> void:
	_last_action = _trigger_loot
	_loop_timer = 0.0
	var origin3 := Vector3(0.0, _view.height_at(0.0, 0.0), 0.0)
	_fx.spawn_loot_drop(_dummy_pos3[0], origin3, LOOT_NORMAL, 0)
	_fx.spawn_loot_drop(_dummy_pos3[1], origin3, LOOT_BOSS, 2)
	_sfx.play("loot", 0.55)
	_status_label.text = "已触发：掉落光柱（普通 + Boss）"
