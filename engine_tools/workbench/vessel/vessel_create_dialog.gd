@tool
class_name VesselCreateDialog
extends RefCounted

signal completed(result: Dictionary)

const IoScript = preload("res://engine_tools/workbench/vessel/vessel_studio_io.gd")
const TOOL_OUTER_MAX_ROWS: int = 6

var _create_dialog: ConfirmationDialog
var _new_id_edit: LineEdit
var _new_name_edit: LineEdit
var _new_kind_opt: OptionButton
var _new_outer_cols: SpinBox
var _new_outer_rows: SpinBox
var _new_inner_cols: SpinBox
var _new_inner_rows: SpinBox


func build_create_dialog(host: Control) -> void:
	_create_dialog = ConfirmationDialog.new()
	_create_dialog.title = "新建魂器模板"
	_create_dialog.ok_button_text = "创建并打开"
	_create_dialog.confirmed.connect(_on_create_confirmed)
	host.add_child(_create_dialog)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	_create_dialog.add_child(grid)

	VesselPropertyEditor.add_label(grid, "目录 ID (snake_case)")
	_new_id_edit = LineEdit.new()
	_new_id_edit.placeholder_text = "例如 tong_ti_deng"
	_new_id_edit.custom_minimum_size = Vector2(220, 0)
	grid.add_child(_new_id_edit)

	VesselPropertyEditor.add_label(grid, "中文显示名")
	_new_name_edit = LineEdit.new()
	_new_name_edit.placeholder_text = "例如 铜提灯"
	grid.add_child(_new_name_edit)

	VesselPropertyEditor.add_label(grid, "魂器类型")
	_new_kind_opt = OptionButton.new()
	_new_kind_opt.add_item("COMBAT（可装备战斗）", 0)
	_new_kind_opt.add_item("TOOL（仓库工具）", 1)
	_new_kind_opt.item_selected.connect(_on_kind_selected)
	grid.add_child(_new_kind_opt)

	VesselPropertyEditor.add_label(grid, "外形占格 (列 / 行)")
	var outer_h := HBoxContainer.new()
	_new_outer_cols = VesselPropertyEditor.make_spin(2, 1, ContainerSpecs.VESSEL_GRID_COLUMNS)
	_new_outer_rows = VesselPropertyEditor.make_spin(2, 1, ContainerSpecs.VESSEL_GRID_ROWS)
	outer_h.add_child(_new_outer_cols)
	outer_h.add_child(_new_outer_rows)
	grid.add_child(outer_h)

	VesselPropertyEditor.add_label(grid, "内部网格 (列 / 行)")
	var inner_h := HBoxContainer.new()
	_new_inner_cols = VesselPropertyEditor.make_spin(6, 1, 16)
	_new_inner_rows = VesselPropertyEditor.make_spin(2, 1, 8)
	inner_h.add_child(_new_inner_cols)
	inner_h.add_child(_new_inner_rows)
	grid.add_child(inner_h)
	_sync_outer_row_limit()


func open_create_dialog() -> void:
	_new_id_edit.text = ""
	_new_name_edit.text = ""
	_new_kind_opt.select(0)
	_sync_outer_row_limit()
	_new_outer_cols.value = 2
	_new_outer_rows.value = 2
	_new_inner_cols.value = 6
	_new_inner_rows.value = 2
	_create_dialog.popup_centered()


func _on_kind_selected(_idx: int) -> void:
	_sync_outer_row_limit()


func _sync_outer_row_limit() -> void:
	var max_rows := (
			TOOL_OUTER_MAX_ROWS
			if _new_kind_opt.selected == 1
			else ContainerSpecs.VESSEL_GRID_ROWS
	)
	_new_outer_rows.max_value = float(max_rows)
	if _new_outer_rows.value > float(max_rows):
		_new_outer_rows.value = float(max_rows)


func _on_create_confirmed() -> void:
	var kind := "TOOL" if _new_kind_opt.selected == 1 else "COMBAT"
	var res: Dictionary = IoScript.create_new_vessel(
			_new_id_edit.text,
			_new_name_edit.text,
			kind,
			Vector2i(int(_new_outer_cols.value), int(_new_outer_rows.value)),
			Vector2i(int(_new_inner_cols.value), int(_new_inner_rows.value))
	)
	completed.emit(res)
