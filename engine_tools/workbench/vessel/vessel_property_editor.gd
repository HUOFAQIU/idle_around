@tool
class_name VesselPropertyEditor
extends RefCounted

signal dirty_changed(value: bool)
signal preview_requested


var selected_entry: Callable
var form_box: VBoxContainer
var _grid_preview_box: GridContainer


static func add_label(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	parent.add_child(lbl)


static func make_spin(val: int, min_v: int, max_v: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = float(min_v)
	s.max_value = float(max_v)
	s.step = 1.0
	s.value = float(val)
	return s


func rebuild_form() -> void:
	for child in form_box.get_children():
		form_box.remove_child(child)
		child.queue_free()

	var entry: Dictionary = selected_entry.call()
	if entry.is_empty():
		add_label(form_box, "未发现魂器，点左侧「+ 新建魂器」开始创建。")
		return
	var vessel := entry["vessel"] as SoulVesselData

	_build_vessel_properties(entry, vessel)

	_add_section(form_box, "内部魂灵容器网格")
	var inner_h := HBoxContainer.new()
	inner_h.add_theme_constant_override("separation", 8)
	form_box.add_child(inner_h)
	var i_cols := make_spin(vessel.container_columns, 1, 16)
	i_cols.prefix = "内部列:"
	i_cols.value_changed.connect(func(v: float) -> void:
		vessel.container_columns = int(v)
		dirty_changed.emit(true)
		_rebuild_grid_visual(vessel)
		preview_requested.emit()
	)
	var i_rows := make_spin(vessel.container_rows, 1, 8)
	i_rows.prefix = "内部行:"
	i_rows.value_changed.connect(func(v: float) -> void:
		vessel.container_rows = int(v)
		dirty_changed.emit(true)
		_rebuild_grid_visual(vessel)
		preview_requested.emit()
	)
	inner_h.add_child(i_cols)
	inner_h.add_child(i_rows)

	var grid_panel := PanelContainer.new()
	form_box.add_child(grid_panel)
	_grid_preview_box = GridContainer.new()
	_grid_preview_box.add_theme_constant_override("h_separation", 4)
	_grid_preview_box.add_theme_constant_override("v_separation", 4)
	grid_panel.add_child(_grid_preview_box)
	_rebuild_grid_visual(vessel)

	_build_stat_bonuses_editor(vessel)

	_add_section(form_box, "Tooltip 文案块（多段用单独一行 --- 分隔）")
	var edit := TextEdit.new()
	edit.custom_minimum_size = Vector2(0, 120)
	edit.text = "\n---\n".join(vessel.tooltip_blocks)
	edit.text_changed.connect(func() -> void:
		var parts := edit.text.split("\n---\n")
		var next: Array[String] = []
		for part in parts:
			next.append(part)
		vessel.tooltip_blocks = next
		dirty_changed.emit(true)
		preview_requested.emit()
	)
	form_box.add_child(edit)

	preview_requested.emit()


func _build_vessel_properties(entry: Dictionary, vessel: SoulVesselData) -> void:
	_add_section(form_box, "基础信息与外形占格")
	var base_grid := GridContainer.new()
	base_grid.columns = 2
	base_grid.add_theme_constant_override("h_separation", 10)
	base_grid.add_theme_constant_override("v_separation", 6)
	form_box.add_child(base_grid)

	add_label(base_grid, "资源 ID")
	var id_lbl := Label.new()
	id_lbl.text = "%s  (%s)" % [String(entry["id"]), String(entry["path"])]
	id_lbl.modulate = Color(0.72, 0.78, 0.88)
	base_grid.add_child(id_lbl)

	add_label(base_grid, "中文名")
	var name_edit := LineEdit.new()
	name_edit.text = vessel.item_name
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(v: String) -> void:
		vessel.item_name = v
		dirty_changed.emit(true)
		preview_requested.emit()
	)
	base_grid.add_child(name_edit)

	add_label(base_grid, "魂器类型")
	var kind_opt := OptionButton.new()
	kind_opt.add_item("COMBAT（可装备到角色魂器网格）", 0)
	kind_opt.add_item("TOOL（仅放仓库/背包）", 1)
	kind_opt.select(1 if vessel.vessel_kind == "TOOL" else 0)
	kind_opt.item_selected.connect(func(idx: int) -> void:
		vessel.vessel_kind = "TOOL" if idx == 1 else "COMBAT"
		dirty_changed.emit(true)
		preview_requested.emit()
	)
	base_grid.add_child(kind_opt)

	add_label(base_grid, "外形占格 (列 × 行)")
	var outer_h := HBoxContainer.new()
	outer_h.add_theme_constant_override("separation", 8)
	var o_cols := make_spin(vessel.columns, 1, 9)
	o_cols.prefix = "列:"
	o_cols.value_changed.connect(func(v: float) -> void:
		vessel.columns = int(v)
		dirty_changed.emit(true)
		preview_requested.emit()
	)
	var o_rows := make_spin(vessel.rows, 1, 6)
	o_rows.prefix = "行:"
	o_rows.value_changed.connect(func(v: float) -> void:
		vessel.rows = int(v)
		dirty_changed.emit(true)
		preview_requested.emit()
	)
	outer_h.add_child(o_cols)
	outer_h.add_child(o_rows)
	base_grid.add_child(outer_h)


func _rebuild_grid_visual(vessel: SoulVesselData) -> void:
	if _grid_preview_box == null:
		return
	for child in _grid_preview_box.get_children():
		_grid_preview_box.remove_child(child)
		child.queue_free()
	_grid_preview_box.columns = maxi(vessel.container_columns, 1)
	var total := vessel.container_columns * vessel.container_rows
	for _i in range(total):
		var cell := ColorRect.new()
		cell.custom_minimum_size = Vector2(28, 28)
		cell.color = Color(0.24, 0.30, 0.40, 1.0)
		_grid_preview_box.add_child(cell)


func _add_section(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.modulate = Color(0.86, 0.92, 1.0)
	parent.add_child(lbl)


func _build_stat_bonuses_editor(vessel: SoulVesselData) -> void:
	_add_section(form_box, "容器级属性加成（stat_bonuses）")
	if vessel.stat_bonuses.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "暂无容器级属性加成，点击下方「+ 添加属性加成」配置"
		empty_lbl.add_theme_color_override("font_color", Color(0.58, 0.65, 0.74))
		empty_lbl.add_theme_font_size_override("font_size", 12)
		form_box.add_child(empty_lbl)
	for raw_key in vessel.stat_bonuses.keys():
		var attr_key := StringName(String(raw_key))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		form_box.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s (%s)" % [SoulAttrKeys.display_name(attr_key), String(attr_key)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var val_spin := SpinBox.new()
		val_spin.min_value = -9999.0
		val_spin.max_value = 9999.0
		val_spin.step = 0.5
		val_spin.value = float(vessel.stat_bonuses[raw_key])
		val_spin.value_changed.connect(func(v: float) -> void:
			vessel.stat_bonuses[raw_key] = v
			dirty_changed.emit(true)
			preview_requested.emit()
		)
		row.add_child(val_spin)

		var del_btn := Button.new()
		del_btn.text = "×"
		del_btn.pressed.connect(func() -> void:
			vessel.stat_bonuses.erase(raw_key)
			dirty_changed.emit(true)
			rebuild_form()
		)
		row.add_child(del_btn)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 6)
	form_box.add_child(add_row)

	var key_opt := OptionButton.new()
	key_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in SoulAttrKeys.ALL_KEYS:
		key_opt.add_item("%s (%s)" % [SoulAttrKeys.display_name(k), String(k)])
	add_row.add_child(key_opt)

	var add_btn := Button.new()
	add_btn.text = "+ 添加属性加成"
	add_btn.pressed.connect(func() -> void:
		var idx := key_opt.selected
		if idx >= 0 and idx < SoulAttrKeys.ALL_KEYS.size():
			var key := SoulAttrKeys.ALL_KEYS[idx]
			if not vessel.stat_bonuses.has(key):
				vessel.stat_bonuses[key] = 10.0
				dirty_changed.emit(true)
				rebuild_form()
	)
	add_row.add_child(add_btn)
