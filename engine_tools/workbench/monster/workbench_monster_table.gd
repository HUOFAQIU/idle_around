class_name WorkbenchMonsterTable
extends PanelContainer

signal edit_monster_requested(index: int)
signal data_modified(status_msg: String)

const StudioData := preload("res://engine_tools/workbench/monster/workbench_monster_data.gd")
const PANEL_BG := Color(0.08, 0.10, 0.14, 0.96)
const HEADER_BG := Color(0.14, 0.18, 0.24, 1.0)
const PANEL_BORDER := Color(0.40, 0.48, 0.60, 0.95)
const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)
const OK_COLOR := Color(0.45, 0.92, 0.58, 1.0)
const WARN_COLOR := Color(1.0, 0.78, 0.35, 1.0)

const KIND_ITEMS: Array[String] = ["Enemy", "Friend", "Both"]
const TIER_ITEMS: Array[String] = ["Mob", "Elite", "Boss"]
const MOVE_ITEMS: Array[String] = ["Chase", "Orbit", "Hold"]
const AI_ITEMS: Array[String] = ["Nearest", "LowHP", "HighTier", "Guard", "Support"]

var _data: StudioData
var _monster_rows_box: VBoxContainer
var _soul_rows_box: VBoxContainer
var _info_label: Label
var _dragging: bool = false
var _drag_offset := Vector2.ZERO


func setup(data: StudioData) -> void:
	_data = data
	visible = false
	z_index = 50
	custom_minimum_size = Vector2(1060, 560)
	size = Vector2(1080, 580)
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	add_theme_stylebox_override("panel", sb)
	_build_ui()


func open_table() -> void:
	refresh()
	var vp_sz := get_viewport_rect().size
	var target_w := minf(1100.0, maxf(760.0, vp_sz.x - 80.0))
	var target_h := minf(620.0, maxf(400.0, vp_sz.y - 100.0))
	size = Vector2(target_w, target_h)
	position = (vp_sz - size) * 0.5
	visible = true


func close_table() -> void:
	visible = false


func refresh() -> void:
	if _data == null:
		return
	_rebuild_monster_table()
	_rebuild_soul_reverse_table()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			close_table()
			get_viewport().set_input_as_handled()


func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if _dragging:
				_drag_offset = get_global_mouse_position() - global_position
	elif event is InputEventMouseMotion and _dragging:
		var vp_sz := get_viewport_rect().size
		var next_pos := get_global_mouse_position() - _drag_offset
		next_pos.x = clampf(next_pos.x, 8.0, maxf(8.0, vp_sz.x - size.x - 8.0))
		next_pos.y = clampf(next_pos.y, 8.0, maxf(8.0, vp_sz.y - size.y - 8.0))
		global_position = next_pos


func _build_ui() -> void:
	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 8)
	add_child(root_box)

	_build_table_header(root_box)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(tabs)

	var m_tab := VBoxContainer.new()
	m_tab.name = "全怪物数值总表"
	m_tab.add_theme_constant_override("separation", 6)
	tabs.add_child(m_tab)

	m_tab.add_child(_make_header_row([
		["怪物", 140],
		["阵营", 86],
		["阶位", 78],
		["每级血量", 86],
		["移速", 74],
		["半径", 70],
		["走位", 84],
		["攻击AI", 96],
		["魂灵/体检", 140],
		["操作", 100],
	]))

	var m_scroll := ScrollContainer.new()
	m_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m_tab.add_child(m_scroll)

	_monster_rows_box = VBoxContainer.new()
	_monster_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_monster_rows_box.add_theme_constant_override("separation", 4)
	m_scroll.add_child(_monster_rows_box)

	var s_tab := VBoxContainer.new()
	s_tab.name = "魂灵掉落反查"
	s_tab.add_theme_constant_override("separation", 6)
	tabs.add_child(s_tab)

	s_tab.add_child(_make_header_row([
		["魂灵名称", 180],
		["属性摘要", 220],
		["掉落来源怪物（及掉率）", 500],
	]))

	var s_scroll := ScrollContainer.new()
	s_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s_tab.add_child(s_scroll)

	_soul_rows_box = VBoxContainer.new()
	_soul_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_soul_rows_box.add_theme_constant_override("separation", 4)
	s_scroll.add_child(_soul_rows_box)


func _build_table_header(root_box: VBoxContainer) -> void:
	var header_panel := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = HEADER_BG
	hsb.set_corner_radius_all(5)
	hsb.content_margin_left = 10
	hsb.content_margin_right = 6
	hsb.content_margin_top = 4
	hsb.content_margin_bottom = 4
	header_panel.add_theme_stylebox_override("panel", hsb)
	header_panel.mouse_default_cursor_shape = Control.CURSOR_MOVE
	header_panel.gui_input.connect(_on_header_gui_input)
	root_box.add_child(header_panel)

	var header_bar := HBoxContainer.new()
	header_bar.add_theme_constant_override("separation", 8)
	header_panel.add_child(header_bar)

	var title_lbl := Label.new()
	title_lbl.text = "全怪物数值横评总表 & 魂灵掉落反查（拖动此栏移动 · Esc 关闭）"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", TITLE_COLOR)
	header_bar.add_child(title_lbl)

	var close_btn := Button.new()
	close_btn.text = "关闭 ×"
	close_btn.pressed.connect(close_table)
	header_bar.add_child(close_btn)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	root_box.add_child(bar)

	var save_all_btn := Button.new()
	save_all_btn.text = "全部保存 .tres"
	save_all_btn.pressed.connect(_on_save_all)
	bar.add_child(save_all_btn)

	var reload_btn := Button.new()
	reload_btn.text = "刷新列表"
	reload_btn.pressed.connect(refresh)
	bar.add_child(reload_btn)

	_info_label = Label.new()
	_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_info_label.add_theme_color_override("font_color", SUB_COLOR)
	bar.add_child(_info_label)


func _make_header_row(cols: Array[Array]) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for col in cols:
		var lbl := Label.new()
		lbl.text = String(col[0])
		lbl.custom_minimum_size = Vector2(float(col[1]), 0)
		lbl.add_theme_color_override("font_color", TITLE_COLOR)
		row.add_child(lbl)
	return row


func _rebuild_monster_table() -> void:
	for c in _monster_rows_box.get_children():
		c.queue_free()
	var friend_cnt: int = 0
	for i in range(_data.monsters.size()):
		var entry := _data.monsters[i]
		var m := entry.get("resource") as MonsterData
		if m == null:
			continue
		if m.unit_kind == MonsterData.UnitKind.FRIEND:
			friend_cnt += 1
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_monster_rows_box.add_child(row)

		var disp: String = m.display_name if not m.display_name.is_empty() else String(entry.get("id", ""))
		var name_lbl := Label.new()
		name_lbl.text = disp
		name_lbl.tooltip_text = String(entry.get("id", ""))
		name_lbl.custom_minimum_size = Vector2(140, 0)
		name_lbl.clip_text = true
		row.add_child(name_lbl)

		row.add_child(_make_opt(KIND_ITEMS, int(m.unit_kind), 86, func(v: int) -> void:
			m.unit_kind = v as MonsterData.UnitKind
		))
		row.add_child(_make_opt(TIER_ITEMS, int(m.tier), 78, func(v: int) -> void:
			m.tier = v as MonsterData.Tier
		))
		row.add_child(_make_spin(
				m.health_per_level,
				WorkbenchTheme.NumericRange.new(1.0, 50000.0, 10.0),
				86,
			func(v: float) -> void:
				m.health_per_level = v
		))
		row.add_child(_make_spin(
				m.move_speed,
				WorkbenchTheme.NumericRange.new(0.0, 500.0, 0.5),
				74,
			func(v: float) -> void:
				m.move_speed = v
		))
		row.add_child(_make_spin(
				m.body_radius,
				WorkbenchTheme.NumericRange.new(2.0, 128.0, 0.5),
				70,
			func(v: float) -> void:
				m.body_radius = v
		))
		row.add_child(_make_opt(MOVE_ITEMS, int(m.movement_style), 84, func(v: int) -> void:
			m.movement_style = v as MonsterData.MovementStyle
		))
		row.add_child(_make_opt(AI_ITEMS, int(m.attack_ai), 96, func(v: int) -> void:
			m.attack_ai = v as MonsterData.AttackAI
		))

		_add_monster_actions(row, m, i, entry)

	_info_label.text = "共 %d 个单位（其中 Friend 伙伴 %d 个）· %d 颗魂灵" % [
		_data.monsters.size(),
		friend_cnt,
		_data.souls.size(),
	]


func _add_monster_actions(row: HBoxContainer, m: MonsterData, i: int, entry: Dictionary) -> void:
	var warns := _data.collect_audit_warnings(m)
	var info := Label.new()
	info.custom_minimum_size = Vector2(140, 0)
	info.text = "%d 魂灵 · %s" % [m.soul_entries.size(), "✓" if warns.is_empty() else ("⚠%d" % warns.size())]
	info.tooltip_text = "校验通过" if warns.is_empty() else "\n".join(warns)
	info.add_theme_color_override("font_color", OK_COLOR if warns.is_empty() else WARN_COLOR)
	row.add_child(info)

	var row_idx := i
	var ops := HBoxContainer.new()
	ops.custom_minimum_size = Vector2(100, 0)
	ops.add_theme_constant_override("separation", 4)
	row.add_child(ops)

	var edit_btn := Button.new()
	edit_btn.text = "编辑"
	edit_btn.pressed.connect(func() -> void:
		edit_monster_requested.emit(row_idx)
		close_table()
	)
	ops.add_child(edit_btn)

	var save_btn := Button.new()
	save_btn.text = "存"
	save_btn.pressed.connect(func() -> void:
		var res := _data.save_monster(entry)
		data_modified.emit(String(res.get("message", "")))
		_rebuild_monster_table()
	)
	ops.add_child(save_btn)


func _rebuild_soul_reverse_table() -> void:
	for c in _soul_rows_box.get_children():
		c.queue_free()
	for s_entry in _data.souls:
		var soul := s_entry.get("resource") as SoulData
		if soul == null:
			continue
		var soul_id := StringName(String(s_entry.get("id", "")))
		var carriers := _soul_carriers(soul_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_soul_rows_box.add_child(row)

		var n_lbl := Label.new()
		n_lbl.text = String(s_entry.get("label", ""))
		n_lbl.custom_minimum_size = Vector2(180, 0)
		n_lbl.clip_text = true
		row.add_child(n_lbl)

		var sum_lbl := Label.new()
		sum_lbl.text = _data.format_soul_summary(soul)
		sum_lbl.custom_minimum_size = Vector2(220, 0)
		sum_lbl.add_theme_color_override("font_color", SUB_COLOR)
		row.add_child(sum_lbl)

		var c_lbl := Label.new()
		c_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if carriers.is_empty():
			c_lbl.text = "⚠ 暂无怪物携带/掉落"
			c_lbl.add_theme_color_override("font_color", WARN_COLOR)
		else:
			c_lbl.text = "、".join(carriers)
			c_lbl.add_theme_color_override("font_color", OK_COLOR)
		row.add_child(c_lbl)


func _soul_carriers(soul_id: StringName) -> Array[String]:
	var carriers: Array[String] = []
	for m_entry in _data.monsters:
		var m := m_entry.get("resource") as MonsterData
		if m == null:
			continue
		for se in m.soul_entries:
			if se != null and not soul_id.is_empty() and se.soul_id == soul_id:
				var m_name: String = (
						m.display_name
						if not m.display_name.is_empty()
						else String(m_entry.get("id", ""))
				)
				carriers.append("%s (%.0f%%)" % [m_name, se.drop_chance * 100.0])
	return carriers


func _make_opt(
		items: Array[String],
		selected_idx: int,
		min_w: float,
		cb: Callable
) -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(min_w, 0)
	for it in items:
		opt.add_item(it)
	opt.select(clampi(selected_idx, 0, items.size() - 1))
	opt.item_selected.connect(cb)
	return opt


func _make_spin(
		val: float,
		limits: WorkbenchTheme.NumericRange,
		min_w: float,
		cb: Callable
) -> SpinBox:
	var sp := SpinBox.new()
	sp.custom_minimum_size = Vector2(min_w, 0)
	sp.min_value = limits.minimum
	sp.max_value = limits.maximum
	sp.step = limits.step
	sp.value = val
	sp.value_changed.connect(cb)
	return sp


func _on_save_all() -> void:
	var saved: int = 0
	for entry in _data.monsters:
		var res := _data.save_monster(entry)
		if bool(res.get("ok", false)):
			saved += 1
	data_modified.emit("已批量保存 %d 个怪物资源" % saved)
	refresh()
