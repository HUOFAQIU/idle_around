class_name MonsterStatsEditor
extends VBoxContainer

signal dirty_changed
signal visuals_refresh_requested
signal subject_label_refresh_requested
signal body_radius_changed(value: float)
signal attached_vessel_changed(vessel: SoulVesselData)
signal open_vessel_requested(vessel_id: String)
signal save_vessel_requested(entry: Dictionary)
signal status_changed(msg: String, is_warn: bool)

const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)
const FRIEND_COLOR := Color(0.45, 0.90, 1.0, 1.0)

const UNIT_KIND_LABELS: Array[String] = ["Enemy (敌方)", "Friend (伙伴)", "Both (通用)"]
const TIER_LABELS: Array[String] = ["Mob (小怪)", "Elite (精英)", "Boss (首领)"]
const MOVE_STYLE_LABELS: Array[String] = ["Chase (直追)", "Orbit (绕圈)", "Hold Ring (保持交战环)"]
const ENGAGE_RING_LABELS: Array[String] = [
	"自动推导（按魂灵最高环）",
	"1 · 近一",
	"2 · 近二",
	"3 · 近三",
	"4 · 中一",
	"5 · 中二",
	"6 · 中三",
	"7 · 远一",
	"8 · 远二",
	"9 · 远三",
]
const ATTACK_AI_LABELS: Array[String] = [
	"Nearest (最近目标)",
	"Lowest HP (优先残血)",
	"Highest Tier (优先高阶)",
	"Guard Player (护卫主角)",
	"Support Player (辅助主角)",
]

var _syncing_ui: bool = false
var _monster: MonsterData
var _vessels: Array[Dictionary] = []

var _player_info_lbl: Label
var _player_vessel_section: VBoxContainer
var _player_vessel_opt: OptionButton
var _attached_vessel_scale_row: HBoxContainer
var _attached_vessel_scale_slider: HSlider
var _attached_vessel_scale_val: Label

var _monster_box: VBoxContainer
var _icon_rect: TextureRect
var _name_edit: LineEdit
var _kind_opt: OptionButton
var _tier_opt: OptionButton
var _hp_spin: SpinBox
var _speed_spin: SpinBox
var _radius_spin: SpinBox
var _move_opt: OptionButton
var _engage_ring_opt: OptionButton
var _ai_opt: OptionButton


static func add_section_title(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", TITLE_COLOR)
	parent.add_child(lbl)


static func add_option_row(
		parent: Control,
		label_text: String,
		items: Array[String],
		cb: Callable
) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for item in items:
		opt.add_item(item)
	opt.item_selected.connect(cb)
	row.add_child(opt)
	return opt


static func add_spin_row(
		parent: Control,
		label_text: String,
		limits: WorkbenchTheme.NumericRange,
		cb: Callable
) -> SpinBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var spin := SpinBox.new()
	spin.min_value = limits.minimum
	spin.max_value = limits.maximum
	spin.step = limits.step
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.value_changed.connect(cb)
	row.add_child(spin)
	return spin


static func add_slider_row(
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
	lbl.custom_minimum_size = Vector2(96, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = limits.minimum
	slider.max_value = limits.maximum
	slider.step = limits.step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(44, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val_lbl)
	slider.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.2f" % v
		cb.call(v)
	)
	return [slider, val_lbl]


func build() -> void:
	add_theme_constant_override("separation", 8)
	_player_info_lbl = Label.new()
	_player_info_lbl.visible = false
	_player_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_player_info_lbl.add_theme_color_override("font_color", FRIEND_COLOR)
	add_child(_player_info_lbl)

	_build_player_vessel_section()
	_build_monster_header()
	_add_monster_stats()
	_add_monster_behavior()


func populate_vessels(vessels: Array[Dictionary]) -> void:
	_vessels = vessels
	if _player_vessel_opt == null:
		return
	var prev_idx := _player_vessel_opt.selected
	_player_vessel_opt.clear()
	_player_vessel_opt.add_item("不挂载")
	for v in _vessels:
		_player_vessel_opt.add_item(String(v.get("label", "Vessel")))
	if prev_idx >= 0 and prev_idx < _player_vessel_opt.item_count:
		_player_vessel_opt.select(prev_idx)
	elif _player_vessel_opt.item_count > 1:
		_player_vessel_opt.select(1)
	else:
		_player_vessel_opt.select(0)


func sync_from_player(_ch: CharacterDefinition) -> void:
	_monster = null
	_monster_box.visible = false
	_player_info_lbl.visible = true
	_player_vessel_section.visible = true
	_player_info_lbl.text = (
			"主角模型预览模式（支持挂接魂器漂浮预览、缩放、动作、受击闪白；"
			+ "点「保存 .tres」可保存 visual_scale）"
	)
	_apply_selected_player_vessel()


func sync_from_monster(m: MonsterData) -> void:
	_monster = m
	if m == null:
		return
	_monster_box.visible = true
	_player_info_lbl.visible = false
	_player_vessel_section.visible = false
	_syncing_ui = true
	_icon_rect.texture = m.icon
	_name_edit.text = m.display_name
	_kind_opt.select(int(m.unit_kind))
	_tier_opt.select(int(m.tier))
	_hp_spin.value = m.health_per_level
	_speed_spin.value = m.move_speed
	_radius_spin.value = m.body_radius
	_move_opt.select(int(m.movement_style))
	_engage_ring_opt.select(clampi(m.engage_ring, 0, NineRings.RING_COUNT))
	_ai_opt.select(int(m.attack_ai))
	_syncing_ui = false


func _build_player_vessel_section() -> void:
	_player_vessel_section = VBoxContainer.new()
	_player_vessel_section.visible = false
	_player_vessel_section.add_theme_constant_override("separation", 6)
	add_child(_player_vessel_section)

	var pv_row := HBoxContainer.new()
	pv_row.add_theme_constant_override("separation", 6)
	_player_vessel_section.add_child(pv_row)
	var pv_lbl := Label.new()
	pv_lbl.text = "挂载魂器"
	pv_lbl.custom_minimum_size = Vector2(72, 0)
	pv_row.add_child(pv_lbl)
	_player_vessel_opt = OptionButton.new()
	_player_vessel_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_vessel_opt.item_selected.connect(func(_idx: int) -> void:
		_apply_selected_player_vessel()
	)
	pv_row.add_child(_player_vessel_opt)

	var jump_vessel_btn := Button.new()
	jump_vessel_btn.text = "↗"
	jump_vessel_btn.focus_mode = Control.FOCUS_NONE
	jump_vessel_btn.tooltip_text = "跳到「魂器 Vessel」编辑当前挂载的魂器"
	jump_vessel_btn.pressed.connect(func() -> void:
		var v_entry := _selected_attached_vessel_entry()
		var vid := String(v_entry.get("id", ""))
		if vid.is_empty():
			status_changed.emit("请先选择一个挂载魂器", true)
			return
		open_vessel_requested.emit(vid)
	)
	pv_row.add_child(jump_vessel_btn)

	_build_attached_vessel_scale_row()


func _build_attached_vessel_scale_row() -> void:
	_attached_vessel_scale_row = HBoxContainer.new()
	_attached_vessel_scale_row.visible = false
	_attached_vessel_scale_row.add_theme_constant_override("separation", 6)
	_player_vessel_section.add_child(_attached_vessel_scale_row)
	var vs_lbl := Label.new()
	vs_lbl.text = "魂器缩放"
	vs_lbl.custom_minimum_size = Vector2(72, 0)
	_attached_vessel_scale_row.add_child(vs_lbl)
	_attached_vessel_scale_slider = HSlider.new()
	_attached_vessel_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_attached_vessel_scale_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_attached_vessel_scale_slider.min_value = 0.2
	_attached_vessel_scale_slider.max_value = 3.0
	_attached_vessel_scale_slider.step = 0.05
	_attached_vessel_scale_slider.value = 1.0
	_attached_vessel_scale_slider.value_changed.connect(_on_attached_vessel_scale_changed)
	_attached_vessel_scale_row.add_child(_attached_vessel_scale_slider)
	_attached_vessel_scale_val = Label.new()
	_attached_vessel_scale_val.custom_minimum_size = Vector2(40, 0)
	_attached_vessel_scale_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_attached_vessel_scale_val.text = "1.00"
	_attached_vessel_scale_row.add_child(_attached_vessel_scale_val)
	var vs_save_btn := Button.new()
	vs_save_btn.text = "保存"
	vs_save_btn.tooltip_text = "保存当前挂载魂器的 visual_scale 到 .tres"
	vs_save_btn.pressed.connect(func() -> void:
		var entry := _selected_attached_vessel_entry()
		if not entry.is_empty():
			save_vessel_requested.emit(entry)
	)
	_attached_vessel_scale_row.add_child(vs_save_btn)


func _build_monster_header() -> void:
	_monster_box = VBoxContainer.new()
	_monster_box.add_theme_constant_override("separation", 8)
	add_child(_monster_box)
	_monster_box.add_child(HSeparator.new())
	add_section_title(_monster_box, "基础属性 · 类型与 AI")

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	_monster_box.add_child(header)

	_icon_rect = TextureRect.new()
	_icon_rect.custom_minimum_size = Vector2(40, 40)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	header.add_child(_icon_rect)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "怪物显示名"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(func(t: String) -> void:
		if _syncing_ui or _monster == null:
			return
		_monster.display_name = t
		subject_label_refresh_requested.emit()
		dirty_changed.emit()
	)
	header.add_child(_name_edit)


func _add_monster_stats() -> void:
	_kind_opt = add_option_row(_monster_box, "阵营类型", UNIT_KIND_LABELS, func(idx: int) -> void:
		if _syncing_ui or _monster == null:
			return
		_monster.unit_kind = idx as MonsterData.UnitKind
		subject_label_refresh_requested.emit()
		visuals_refresh_requested.emit()
		dirty_changed.emit()
	)
	_tier_opt = add_option_row(_monster_box, "阶位 Tier", TIER_LABELS, func(idx: int) -> void:
		if _syncing_ui or _monster == null:
			return
		_monster.tier = idx as MonsterData.Tier
		dirty_changed.emit()
	)
	_hp_spin = add_spin_row(
			_monster_box,
			"每级血量",
			WorkbenchTheme.NumericRange.new(1.0, 50000.0, 10.0),
		func(v: float) -> void:
			if _syncing_ui or _monster == null:
				return
			_monster.health_per_level = v
			dirty_changed.emit()
	)
	_speed_spin = add_spin_row(
			_monster_box,
			"移速 (px/s)",
			WorkbenchTheme.NumericRange.new(0.0, 500.0, 0.5),
		func(v: float) -> void:
			if _syncing_ui or _monster == null:
				return
			_monster.move_speed = v
			dirty_changed.emit()
	)
	_add_radius_control()


func _add_radius_control() -> void:
	_radius_spin = add_spin_row(
			_monster_box,
			"碰撞半径 (px)",
			WorkbenchTheme.NumericRange.new(2.0, 128.0, 0.5),
		func(v: float) -> void:
			if _syncing_ui or _monster == null:
				return
			body_radius_changed.emit(v)
	)


func _add_monster_behavior() -> void:
	_move_opt = add_option_row(_monster_box, "走位风格", MOVE_STYLE_LABELS, func(idx: int) -> void:
		if _syncing_ui or _monster == null:
			return
		_monster.movement_style = idx as MonsterData.MovementStyle
		dirty_changed.emit()
	)
	_engage_ring_opt = add_option_row(
			_monster_box, "交战环", ENGAGE_RING_LABELS,
		func(idx: int) -> void:
			if _syncing_ui or _monster == null:
				return
			_monster.engage_ring = idx
			visuals_refresh_requested.emit()
			dirty_changed.emit()
	)
	_ai_opt = add_option_row(_monster_box, "攻击 AI", ATTACK_AI_LABELS, func(idx: int) -> void:
		if _syncing_ui or _monster == null:
			return
		_monster.attack_ai = idx as MonsterData.AttackAI
		dirty_changed.emit()
	)


func _selected_attached_vessel_entry() -> Dictionary:
	if _player_vessel_opt == null:
		return {}
	var sel := _player_vessel_opt.selected
	if sel <= 0:
		return {}
	var v_idx := sel - 1
	if v_idx >= 0 and v_idx < _vessels.size():
		return _vessels[v_idx]
	return {}


func _on_attached_vessel_scale_changed(v: float) -> void:
	if _syncing_ui:
		return
	var entry := _selected_attached_vessel_entry()
	var vessel := entry.get("resource") as SoulVesselData
	if vessel == null:
		return
	vessel.visual_scale = v
	if _attached_vessel_scale_val != null:
		_attached_vessel_scale_val.text = "%.2f" % v


func _apply_selected_player_vessel() -> void:
	var entry := _selected_attached_vessel_entry()
	var v_res := entry.get("resource") as SoulVesselData if not entry.is_empty() else null
	attached_vessel_changed.emit(v_res)
	if _attached_vessel_scale_row != null:
		_attached_vessel_scale_row.visible = (v_res != null)
	if v_res != null and _attached_vessel_scale_slider != null:
		_syncing_ui = true
		_attached_vessel_scale_slider.value = v_res.visual_scale
		if _attached_vessel_scale_val != null:
			_attached_vessel_scale_val.text = "%.2f" % v_res.visual_scale
		_syncing_ui = false
