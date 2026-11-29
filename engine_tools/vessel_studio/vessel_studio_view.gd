@tool
extends Control

const IO_SCRIPT = preload("res://engine_tools/vessel_studio/vessel_studio_io.gd")

const STAT_LABELS: Array[String] = ["DAMAGE_BONUS（容器内魂灵直伤加成）"]

var _entries: Array[Dictionary] = []
var _selected_folder: String = ""
var _kind_filter: String = ""
var _search_text: String = ""

var _list_box: VBoxContainer
var _count_label: Label
var _form_box: VBoxContainer
var _grid_preview_box: GridContainer
var _preview_icon: TextureRect
var _preview_rich: RichTextLabel
var _metrics_label: Label
var _validation_label: Label
var _status_label: Label
var _create_dialog: ConfirmationDialog
var _delete_dialog: ConfirmationDialog
var _new_id_edit: LineEdit
var _new_name_edit: LineEdit
var _new_kind_opt: OptionButton
var _new_outer_cols: SpinBox
var _new_outer_rows: SpinBox
var _new_inner_cols: SpinBox
var _new_inner_rows: SpinBox


func _ready() -> void:
	_build_ui()
	_reload_vessels()


func on_tab_shown() -> void:
	if _list_box != null:
		_reload_vessels()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.118, 0.137, 0.176, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	margin.add_child(root_v)

	var main_h := HSplitContainer.new()
	main_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(main_h)

	_build_left_sidebar(main_h)

	var right_split := HSplitContainer.new()
	right_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_h.add_child(right_split)

	_build_center_editor(right_split)
	_build_right_preview(right_split)
	_build_bottom_bar(root_v)
	_build_create_dialog()
	_build_delete_dialog()


func _build_left_sidebar(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(240, 0)
	parent.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Label.new()
	title.text = "魂器库"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	head.add_child(title)
	_count_label = Label.new()
	_count_label.modulate = Color(0.7, 0.76, 0.86)
	head.add_child(_count_label)

	var search := LineEdit.new()
	search.placeholder_text = "搜索魂器名或 ID..."
	search.text_changed.connect(func(t: String) -> void:
		_search_text = t.strip_edges().to_lower()
		_rebuild_list()
	)
	v.add_child(search)

	var new_btn := Button.new()
	new_btn.text = "+ 新建魂器"
	new_btn.pressed.connect(_open_create_dialog)
	v.add_child(new_btn)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 4)
	v.add_child(filter_row)
	for item in [
		{"label": "全部", "kind": ""},
		{"label": "战斗 COMBAT", "kind": "COMBAT"},
		{"label": "工具 TOOL", "kind": "TOOL"},
	]:
		var btn := Button.new()
		btn.text = String(item["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var kind_val := String(item["kind"])
		btn.pressed.connect(func() -> void:
			_kind_filter = kind_val
			_rebuild_list()
		)
		filter_row.add_child(btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_box)


func _build_center_editor(parent: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(440, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(margin)

	_form_box = VBoxContainer.new()
	_form_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form_box.add_theme_constant_override("separation", 10)
	margin.add_child(_form_box)


func _build_right_preview(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(410, 0)
	parent.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var head := Label.new()
	head.text = "实时预览（游戏内 Tooltip 样式）"
	head.add_theme_font_size_override("font_size", 16)
	v.add_child(head)

	var card := PanelContainer.new()
	var tip_style := StyleBoxFlat.new()
	tip_style.bg_color = GameColors.to_color(GameColors.TOOLTIP_BG)
	tip_style.border_color = GameColors.to_color(GameColors.TOOLTIP_BORDER)
	tip_style.set_border_width_all(1)
	tip_style.content_margin_left = 12.0
	tip_style.content_margin_right = 12.0
	tip_style.content_margin_top = 10.0
	tip_style.content_margin_bottom = 10.0
	card.add_theme_stylebox_override("panel", tip_style)
	v.add_child(card)

	var card_v := VBoxContainer.new()
	card_v.add_theme_constant_override("separation", 6)
	card.add_child(card_v)

	_preview_icon = TextureRect.new()
	_preview_icon.custom_minimum_size = Vector2(40, 40)
	_preview_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card_v.add_child(_preview_icon)

	_preview_rich = RichTextLabel.new()
	_preview_rich.bbcode_enabled = true
	_preview_rich.fit_content = true
	_preview_rich.scroll_active = false
	_preview_rich.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_rich.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_preview_rich.add_theme_font_size_override("normal_font_size", 14)
	card_v.add_child(_preview_rich)

	v.add_child(HSeparator.new())
	var m_head := Label.new()
	m_head.text = "容量与性价比自检"
	m_head.add_theme_font_size_override("font_size", 15)
	v.add_child(m_head)

	_metrics_label = Label.new()
	_metrics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_metrics_label)

	_validation_label = Label.new()
	_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_validation_label)


func _build_bottom_bar(parent: Control) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	parent.add_child(bar)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.text = "就绪 · 修改后点「保存并写入 .tres」"
	bar.add_child(_status_label)

	var del_btn := Button.new()
	del_btn.text = "删除当前魂器"
	del_btn.modulate = Color(1.0, 0.62, 0.62)
	del_btn.pressed.connect(_open_delete_dialog)
	bar.add_child(del_btn)

	var reload_btn := Button.new()
	reload_btn.text = "刷新魂器库"
	reload_btn.pressed.connect(_reload_vessels)
	bar.add_child(reload_btn)

	var sync_btn := Button.new()
	sync_btn.text = "同步 mod.json"
	sync_btn.pressed.connect(_on_sync_mod_json)
	bar.add_child(sync_btn)

	var save_btn := Button.new()
	save_btn.text = "保存并写入 .tres"
	save_btn.pressed.connect(_on_save_current)
	bar.add_child(save_btn)


func _build_create_dialog() -> void:
	_create_dialog = ConfirmationDialog.new()
	_create_dialog.title = "新建魂器模板"
	_create_dialog.ok_button_text = "创建并打开"
	_create_dialog.confirmed.connect(_on_create_confirmed)
	add_child(_create_dialog)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	_create_dialog.add_child(grid)

	_add_label(grid, "目录 ID (snake_case)")
	_new_id_edit = LineEdit.new()
	_new_id_edit.placeholder_text = "例如 tong_ti_deng"
	_new_id_edit.custom_minimum_size = Vector2(220, 0)
	grid.add_child(_new_id_edit)

	_add_label(grid, "中文显示名")
	_new_name_edit = LineEdit.new()
	_new_name_edit.placeholder_text = "例如 铜提灯"
	grid.add_child(_new_name_edit)

	_add_label(grid, "魂器类型")
	_new_kind_opt = OptionButton.new()
	_new_kind_opt.add_item("COMBAT（可装备战斗）", 0)
	_new_kind_opt.add_item("TOOL（仓库工具）", 1)
	grid.add_child(_new_kind_opt)

	_add_label(grid, "外形占格 (列 / 行)")
	var outer_h := HBoxContainer.new()
	_new_outer_cols = _make_spin(2, 1, 9)
	_new_outer_rows = _make_spin(2, 1, 3)
	outer_h.add_child(_new_outer_cols)
	outer_h.add_child(_new_outer_rows)
	grid.add_child(outer_h)

	_add_label(grid, "内部网格 (列 / 行)")
	var inner_h := HBoxContainer.new()
	_new_inner_cols = _make_spin(6, 1, 16)
	_new_inner_rows = _make_spin(2, 1, 8)
	inner_h.add_child(_new_inner_cols)
	inner_h.add_child(_new_inner_rows)
	grid.add_child(inner_h)


func _build_delete_dialog() -> void:
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = "确认删除魂器"
	_delete_dialog.ok_button_text = "移入回收站并同步"
	_delete_dialog.confirmed.connect(_on_delete_confirmed)
	add_child(_delete_dialog)


func _reload_vessels() -> void:
	_entries = IO_SCRIPT.scan_vessels()
	_count_label.text = "%d" % _entries.size()
	if _selected_folder.is_empty() and not _entries.is_empty():
		_selected_folder = String(_entries[0]["folder"])
	_rebuild_list()
	_rebuild_form()


func _rebuild_list() -> void:
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()

	for entry in _entries:
		var vessel := entry["vessel"] as SoulVesselData
		var folder := String(entry["folder"])
		if not _kind_filter.is_empty() and vessel.vessel_kind != _kind_filter:
			continue
		if not _search_text.is_empty():
			var hay := ("%s %s" % [vessel.item_name, folder]).to_lower()
			if not hay.contains(_search_text):
				continue

		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.toggle_mode = true
		btn.button_pressed = folder == _selected_folder
		var reg_mark := "" if bool(entry["registered"]) else " [未登记]"
		btn.text = "%s  [%s %dx%d]%s" % [
			vessel.item_name,
			vessel.vessel_kind,
			vessel.container_columns,
			vessel.container_rows,
			reg_mark,
		]
		btn.icon = vessel.icon
		btn.expand_icon = true
		btn.custom_minimum_size = Vector2(0, 36)
		btn.pressed.connect(func() -> void:
			_selected_folder = folder
			_rebuild_list()
			_rebuild_form()
		)
		_list_box.add_child(btn)


func _current_entry() -> Dictionary:
	for entry in _entries:
		if String(entry["folder"]) == _selected_folder:
			return entry
	return {}


func _rebuild_form() -> void:
	for child in _form_box.get_children():
		_form_box.remove_child(child)
		child.queue_free()

	var entry := _current_entry()
	if entry.is_empty():
		_add_label(_form_box, "未发现魂器，点左侧「+ 新建魂器」开始创建。")
		return
	var vessel := entry["vessel"] as SoulVesselData

	_add_section(_form_box, "基础信息与外形占格")
	var base_grid := GridContainer.new()
	base_grid.columns = 2
	base_grid.add_theme_constant_override("h_separation", 10)
	base_grid.add_theme_constant_override("v_separation", 6)
	_form_box.add_child(base_grid)

	_add_label(base_grid, "资源 ID")
	var id_lbl := Label.new()
	id_lbl.text = "%s  (%s)" % [String(entry["id"]), String(entry["path"])]
	id_lbl.modulate = Color(0.72, 0.78, 0.88)
	base_grid.add_child(id_lbl)

	_add_label(base_grid, "中文名")
	var name_edit := LineEdit.new()
	name_edit.text = vessel.item_name
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(v: String) -> void:
		vessel.item_name = v
		_refresh_preview()
	)
	base_grid.add_child(name_edit)

	_add_label(base_grid, "魂器类型")
	var kind_opt := OptionButton.new()
	kind_opt.add_item("COMBAT（可装备到角色魂器网格）", 0)
	kind_opt.add_item("TOOL（仅放仓库/背包）", 1)
	kind_opt.select(1 if vessel.vessel_kind == "TOOL" else 0)
	kind_opt.item_selected.connect(func(idx: int) -> void:
		vessel.vessel_kind = "TOOL" if idx == 1 else "COMBAT"
		_refresh_preview()
	)
	base_grid.add_child(kind_opt)

	_add_label(base_grid, "外形占格 (列 × 行)")
	var outer_h := HBoxContainer.new()
	outer_h.add_theme_constant_override("separation", 8)
	var o_cols := _make_spin(vessel.columns, 1, 9)
	o_cols.prefix = "列:"
	o_cols.value_changed.connect(func(v: float) -> void:
		vessel.columns = int(v)
		_refresh_preview()
	)
	var o_rows := _make_spin(vessel.rows, 1, 6)
	o_rows.prefix = "行:"
	o_rows.value_changed.connect(func(v: float) -> void:
		vessel.rows = int(v)
		_refresh_preview()
	)
	outer_h.add_child(o_cols)
	outer_h.add_child(o_rows)
	base_grid.add_child(outer_h)

	_add_section(_form_box, "内部魂灵容器网格")
	var inner_h := HBoxContainer.new()
	inner_h.add_theme_constant_override("separation", 8)
	_form_box.add_child(inner_h)
	var i_cols := _make_spin(vessel.container_columns, 1, 16)
	i_cols.prefix = "内部列:"
	i_cols.value_changed.connect(func(v: float) -> void:
		vessel.container_columns = int(v)
		_rebuild_grid_visual(vessel)
		_refresh_preview()
	)
	var i_rows := _make_spin(vessel.container_rows, 1, 8)
	i_rows.prefix = "内部行:"
	i_rows.value_changed.connect(func(v: float) -> void:
		vessel.container_rows = int(v)
		_rebuild_grid_visual(vessel)
		_refresh_preview()
	)
	inner_h.add_child(i_cols)
	inner_h.add_child(i_rows)

	var grid_panel := PanelContainer.new()
	_form_box.add_child(grid_panel)
	_grid_preview_box = GridContainer.new()
	_grid_preview_box.add_theme_constant_override("h_separation", 4)
	_grid_preview_box.add_theme_constant_override("v_separation", 4)
	grid_panel.add_child(_grid_preview_box)
	_rebuild_grid_visual(vessel)

	_add_section(_form_box, "容器级动态光环（SoulAura）")
	var add_eff := Button.new()
	add_eff.text = "+ 添加容器光环"
	add_eff.pressed.connect(func() -> void:
		var aura := SoulAura.new()
		aura.target_attr = SoulAttrKeys.DAMAGE
		aura.op = SoulAura.Op.ADD
		aura.value = 10.0
		vessel.vessel_auras.append(aura)
		_rebuild_form()
	)
	_form_box.add_child(add_eff)

	for idx in range(vessel.vessel_auras.size()):
		var aura := vessel.vessel_auras[idx]
		if aura == null:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_form_box.add_child(row)

		var attr_opt := OptionButton.new()
		var sel_attr := 0
		for a_idx in range(SoulAttrKeys.ALL_KEYS.size()):
			var k := SoulAttrKeys.ALL_KEYS[a_idx]
			attr_opt.add_item(SoulAttrKeys.display_name(k), a_idx)
			if k == aura.target_attr:
				sel_attr = a_idx
		attr_opt.select(sel_attr)
		attr_opt.item_selected.connect(func(v: int) -> void:
			aura.target_attr = SoulAttrKeys.ALL_KEYS[v]
			_refresh_preview()
		)
		row.add_child(attr_opt)

		var op_opt := OptionButton.new()
		op_opt.add_item("加值 (ADD)", SoulAura.Op.ADD)
		op_opt.add_item("倍率 (MUL)", SoulAura.Op.MUL)
		op_opt.add_item("派生 (DERIVED)", SoulAura.Op.DERIVED)
		op_opt.select(clampi(int(aura.op), 0, 2))
		op_opt.item_selected.connect(func(v: int) -> void:
			aura.op = v as SoulAura.Op
			_refresh_preview()
		)
		row.add_child(op_opt)

		var val_spin := SpinBox.new()
		val_spin.min_value = -9999.0
		val_spin.max_value = 9999.0
		val_spin.step = 0.5
		val_spin.value = aura.value
		val_spin.prefix = "数值:"
		val_spin.value_changed.connect(func(v: float) -> void:
			aura.value = v
			_refresh_preview()
		)
		row.add_child(val_spin)

		var rm := Button.new()
		rm.text = "删除"
		rm.pressed.connect(func() -> void:
			vessel.vessel_auras.remove_at(idx)
			_rebuild_form()
		)
		row.add_child(rm)

	_add_section(_form_box, "Tooltip 文案块（多段用单独一行 --- 分隔）")
	var edit := TextEdit.new()
	edit.custom_minimum_size = Vector2(0, 120)
	edit.text = "\n---\n".join(vessel.tooltip_blocks)
	edit.text_changed.connect(func() -> void:
		var parts := edit.text.split("\n---\n")
		var next: Array[String] = []
		for part in parts:
			next.append(part)
		vessel.tooltip_blocks = next
		_refresh_preview()
	)
	_form_box.add_child(edit)

	_refresh_preview()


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


func _refresh_preview() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var vessel := entry["vessel"] as SoulVesselData
	_preview_icon.texture = vessel.icon
	_preview_rich.text = IO_SCRIPT.build_tooltip_bbcode(vessel)

	var outer_cells := maxi(vessel.columns * vessel.rows, 1)
	var inner_cells := maxi(vessel.container_columns * vessel.container_rows, 0)
	var ratio := float(inner_cells) / float(outer_cells)
	var total_dmg_bonus := 0.0
	for aura in vessel.vessel_auras:
		if aura != null and aura.op == SoulAura.Op.ADD and aura.target_attr == SoulAttrKeys.DAMAGE:
			total_dmg_bonus += aura.value
	var max_small := int(floor(float(inner_cells) / 2.0)) if vessel.container_rows >= 2 else 0
	var max_large := int(floor(float(vessel.container_columns) / 3.0)) * int(floor(float(vessel.container_rows) / 2.0))
	_metrics_label.text = (
		"外形占格: %dx%d (%d 格)  →  内部容量: %dx%d (%d 格)\n空间倍率: %.2fx\n满装估算: 最多 %d 颗小型 / %d 颗大型魂灵\n容器直伤加成总计: +%.0f"
		% [
			vessel.columns,
			vessel.rows,
			outer_cells,
			vessel.container_columns,
			vessel.container_rows,
			inner_cells,
			ratio,
			max_small,
			max_large,
			total_dmg_bonus,
		]
	)

	var errs: Array[String] = IO_SCRIPT.validate_vessel(entry)
	if errs.is_empty():
		_validation_label.text = "✓ 校验通过（0 错误）"
		_validation_label.modulate = Color(0.45, 0.9, 0.55)
	else:
		_validation_label.text = "✗ 发现 %d 项问题：\n- %s" % [errs.size(), "\n- ".join(errs)]
		_validation_label.modulate = Color(0.95, 0.45, 0.45)


func _open_create_dialog() -> void:
	_new_id_edit.text = ""
	_new_name_edit.text = ""
	_new_kind_opt.select(0)
	_new_outer_cols.value = 2
	_new_outer_rows.value = 2
	_new_inner_cols.value = 6
	_new_inner_rows.value = 2
	_create_dialog.popup_centered()


func _on_create_confirmed() -> void:
	var kind := "TOOL" if _new_kind_opt.selected == 1 else "COMBAT"
	var res: Dictionary = IO_SCRIPT.create_new_vessel(
		_new_id_edit.text,
		_new_name_edit.text,
		kind,
		int(_new_outer_cols.value),
		int(_new_outer_rows.value),
		int(_new_inner_cols.value),
		int(_new_inner_rows.value),
	)
	if not bool(res.get("ok", false)):
		_status_label.text = "创建失败：%s" % String(res.get("error", ""))
		return
	IO_SCRIPT.sync_mod_json()
	_selected_folder = String(res["folder"])
	_reload_vessels()
	_notify_editor_fs()
	_status_label.text = "已创建并同步 mod.json：%s" % String(res["path"])


func _open_delete_dialog() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		_status_label.text = "未选中可删除的魂器"
		return
	var vessel := entry["vessel"] as SoulVesselData
	var folder := String(entry["folder"])
	_delete_dialog.dialog_text = "即将把魂器「%s」（目录：%s/%s）移入回收站，并同步 base_mods/core/mod.json。" % [
		vessel.item_name,
		IO_SCRIPT.VESSELS_DIR,
		folder,
	]
	_delete_dialog.popup_centered()


func _on_delete_confirmed() -> void:
	var entry := _current_entry()
	if entry.is_empty():
		return
	var folder := String(entry["folder"])
	var vname := (entry["vessel"] as SoulVesselData).item_name
	var res: Dictionary = IO_SCRIPT.delete_vessel(folder)
	if not bool(res.get("ok", false)):
		_status_label.text = "删除失败：%s" % String(res.get("error", ""))
		return
	_selected_folder = ""
	_reload_vessels()
	_notify_editor_fs()
	_status_label.text = "已删除魂器「%s」并同步 mod.json（剩余 %d 个）" % [vname, int(res.get("count", 0))]


func _on_save_current() -> void:
	var entry := _current_entry()
	var res: Dictionary = IO_SCRIPT.save_vessel_entry(entry)
	if not bool(res.get("ok", false)):
		_status_label.text = "保存失败：%s" % String(res.get("error", ""))
		return
	_notify_editor_fs()
	_status_label.text = "已保存：%s" % String(entry.get("path", ""))
	_refresh_preview()


func _on_sync_mod_json() -> void:
	var res: Dictionary = IO_SCRIPT.sync_mod_json()
	if not bool(res.get("ok", false)):
		_status_label.text = "同步失败：%s" % String(res.get("error", ""))
		return
	_reload_vessels()
	_status_label.text = "已按字母序同步 base_mods/core/mod.json（共 %d 个魂器）" % int(res.get("count", 0))


func _notify_editor_fs() -> void:
	if not Engine.is_editor_hint():
		return
	var editor_iface: Variant = Engine.get_singleton("EditorInterface")
	if editor_iface != null:
		var fs: Variant = editor_iface.call("get_resource_filesystem")
		if fs != null:
			fs.call("scan")


func _add_section(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.modulate = Color(0.86, 0.92, 1.0)
	parent.add_child(lbl)


func _add_label(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	parent.add_child(lbl)


func _make_spin(val: int, min_v: int, max_v: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = float(min_v)
	s.max_value = float(max_v)
	s.step = 1.0
	s.value = float(val)
	return s
