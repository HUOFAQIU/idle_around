@tool
class_name BaseContainerView
extends RefreshableView

signal items_changed

enum CellState {
	EMPTY,
	TAKEN,
	CONFLICT,
	AVILABLE,
}

@export_group("Container Settings")
## 背包名字，如果重复，则显示同一来源的数据
@export var container_name: String = GBIS.DEFAULT_INVENTORY_NAME
## 背包列数，如果背包名字重复，列数需要一样
@export var container_columns: int = 2:
	set(value):
		container_columns = value
		_recalculate_size()
## 背包行数，如果背包名字重复，行数需要一样
@export var container_rows: int = 2:
	set(value):
		container_rows = value
		_recalculate_size()

@export_group("Grid Settings")
## 格子大小
@export var base_size: int = 48:
	set(value):
		base_size = value
		_recalculate_size()
## 格子边框大小
@export var grid_border_size: int = 1:
	set(value):
		grid_border_size = value
		queue_redraw()
## 格子边框颜色
@export var grid_border_color: Color = GameTheme.GRID_BORDER:
	set(value):
		grid_border_color = value
		queue_redraw()
## 格子空置颜色
@export var gird_background_color_empty: Color = GameTheme.GRID_EMPTY:
	set(value):
		gird_background_color_empty = value
		queue_redraw()
## 格子占用颜色
@export var gird_background_color_taken: Color = GameTheme.GRID_TAKEN:
	set(value):
		gird_background_color_taken = value
		queue_redraw()
## 格子冲突颜色
@export var gird_background_color_conflict: Color = GameTheme.GRID_CONFLICT:
	set(value):
		gird_background_color_conflict = value
		queue_redraw()
## 格子可用颜色
@export var grid_background_color_avilable: Color = GameTheme.GRID_AVAILABLE:
	set(value):
		grid_background_color_avilable = value
		queue_redraw()

@export_group("Stack Settings")
## 堆叠数量的字体
@export var stack_num_font: Font:
	set(value):
		stack_num_font = value
		queue_redraw()
## 堆叠数量的字体大小
@export var stack_num_font_size: int = 16:
	set(value):
		stack_num_font_size = value
		queue_redraw()
## 堆叠数量的边距（右下角）
@export var stack_num_margin: int = 4:
	set(value):
		stack_num_margin = value
		queue_redraw()
## 堆叠数量的颜色
@export var stack_num_color: Color = GameTheme.STACK_NUM:
	set(value):
		stack_num_color = value
		queue_redraw()

var _bound_container: ContainerData = null
var _item_container: Control

var _items: Array[ItemView] = []
var _data_item_map: Dictionary[ItemData, ItemView] = {}
var _item_grids_map: Dictionary[ItemView, Array] = {}
var _grid_item_map: Dictionary[Vector2i, ItemView] = {}
var _cell_offset_map: Dictionary[Vector2i, Vector2i] = {}
var _preview_cells: Dictionary[Vector2i, CellState] = {}
var _hovered_grid: Vector2i = Vector2i(-1, -1)


func refresh() -> void:
	super()
	_clear_inv()
	var container_data := _container_data()
	if container_data == null:
		queue_redraw()
		return

	var handled_item: Dictionary[ItemData, ItemView] = {}
	for row in container_rows:
		for col in container_columns:
			var grid := Vector2i(col, row)
			var item_data: ItemData = container_data.grid_item_map.get(grid)
			if item_data and not handled_item.has(item_data):
				var grids: Array[Vector2i] = container_data.item_grids_map[item_data]
				var item := _draw_item(item_data, grids[0])
				handled_item[item_data] = item
				_items.append(item)
				_data_item_map[item_data] = item
				_item_grids_map[item] = grids
				for g in grids:
					_cell_offset_map[g] = g - grids[0]
					_grid_item_map[g] = item
			elif item_data:
				_grid_item_map[grid] = handled_item[item_data]
			else:
				_grid_item_map[grid] = null
	queue_redraw()
	items_changed.emit()


func find_item_view_by_grid(grid_id: Vector2i) -> ItemView:
	return _grid_item_map.get(grid_id)


func find_item_view_by_data(item_data: ItemData) -> ItemView:
	if item_data == null:
		return null
	var item_view := _data_item_map.get(item_data) as ItemView
	if item_view != null and is_instance_valid(item_view):
		return item_view
	return null


func grid_hover(_grid_id: Vector2i) -> void:
	pass


func grid_lose_hover(_grid_id: Vector2i) -> void:
	pass


func handle_grid_click(_grid_id: Vector2i, _offset: Vector2i, _base_size: int) -> void:
	pass


func _handle_grid_input(_grid_id: Vector2i, _event: InputEvent) -> void:
	pass


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseMotion:
		var new_grid := _grid_at_local((event as InputEventMouseMotion).position)
		if new_grid != _hovered_grid:
			if _is_valid_grid(_hovered_grid):
				grid_lose_hover(_hovered_grid)
			_hovered_grid = new_grid
			if _is_valid_grid(_hovered_grid):
				grid_hover(_hovered_grid)
		return
	if event.is_pressed():
		var grid_id := _hovered_grid
		if event is InputEventMouseButton:
			grid_id = _grid_at_local((event as InputEventMouseButton).position)
		if _is_valid_grid(grid_id):
			_handle_grid_input(grid_id, event)


func _on_mouse_exited() -> void:
	if _is_valid_grid(_hovered_grid):
		grid_lose_hover(_hovered_grid)
	_hovered_grid = Vector2i(-1, -1)


func _grid_at_local(local_pos: Vector2) -> Vector2i:
	if base_size <= 0:
		return Vector2i(-1, -1)
	var col := int(floor(local_pos.x / float(base_size)))
	var row := int(floor(local_pos.y / float(base_size)))
	var grid_id := Vector2i(col, row)
	return grid_id if _is_valid_grid(grid_id) else Vector2i(-1, -1)


func _is_valid_grid(grid_id: Vector2i) -> bool:
	return (
			grid_id.x >= 0
			and grid_id.x < container_columns
			and grid_id.y >= 0
			and grid_id.y < container_rows
	)


func _container_data() -> ContainerData:
	if _bound_container != null:
		return _bound_container
	var container_data := GBIS.inventory_service.get_container(container_name)
	if container_data:
		return container_data
	return GBIS.shop_service.get_container(container_name)


func _apply_drag_ghost_style() -> void:
	GBIS.moving_item_service.apply_stack_style(
			base_size, stack_num_font, stack_num_font_size, stack_num_margin, stack_num_color
	)


func _on_visible_changed() -> void:
	if is_visible_in_tree():
		if not GBIS.opened_containers.has(container_name):
			GBIS.opened_containers.append(container_name)
		_sync_on_show()
	else:
		GBIS.opened_containers.erase(container_name)
		_on_mouse_exited()


func _clear_inv() -> void:
	for item in _items:
		if item.get_parent() != null:
			item.get_parent().remove_child(item)
		item.queue_free()
	_items = []
	_data_item_map.clear()
	_item_grids_map = {}
	_grid_item_map = {}
	_cell_offset_map = {}
	_preview_cells.clear()


func _get_grids_by_shape(start: Vector2i, shape: Vector2i) -> Array[Vector2i]:
	var ret: Array[Vector2i] = []
	for row in shape.y:
		for col in shape.x:
			var grid_id := Vector2i(start.x + col, start.y + row)
			if _is_valid_grid(grid_id):
				ret.append(grid_id)
	return ret


func _draw_item(item_data: ItemData, first_grid: Vector2i) -> ItemView:
	var item := ItemView.new(item_data, base_size)
	if stack_num_font:
		item.stack_num_font = stack_num_font
	item.stack_num_font_size = stack_num_font_size
	item.stack_num_margin = stack_num_margin
	item.stack_num_color = stack_num_color
	_item_container.add_child(item)
	item.position = Vector2(first_grid.x * base_size, first_grid.y * base_size)
	return item


func _init_item_container() -> void:
	_item_container = Control.new()
	_item_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_item_container)


func _draw() -> void:
	var inner_size := base_size - grid_border_size * 2
	if Engine.is_editor_hint():
		var font := stack_num_font if stack_num_font else get_theme_font("font")
		for row in container_rows:
			for col in container_columns:
				var x := col * base_size
				var y := row * base_size
				draw_rect(Rect2(x, y, base_size, base_size), grid_border_color, true)
				draw_rect(
						Rect2(x + grid_border_size, y + grid_border_size, inner_size, inner_size),
						gird_background_color_empty,
						true
				)
				var text_size := font.get_string_size("99", HORIZONTAL_ALIGNMENT_RIGHT, -1, stack_num_font_size)
				var pos := Vector2(
						x + base_size - text_size.x - stack_num_margin,
						y + base_size - font.get_descent(stack_num_font_size) - stack_num_margin
				)
				draw_string(
						font,
						pos,
						"99",
						HORIZONTAL_ALIGNMENT_RIGHT,
						-1,
						stack_num_font_size,
						stack_num_color
				)
		return

	for row in container_rows:
		for col in container_columns:
			var grid_id := Vector2i(col, row)
			var x := col * base_size
			var y := row * base_size
			draw_rect(Rect2(x, y, base_size, base_size), grid_border_color, true)
			var fill_color := _cell_fill_color(grid_id)
			draw_rect(
					Rect2(x + grid_border_size, y + grid_border_size, inner_size, inner_size),
					fill_color,
					true
			)


func _cell_fill_color(grid_id: Vector2i) -> Color:
	if _preview_cells.has(grid_id):
		if _preview_cells[grid_id] == CellState.AVILABLE:
			return grid_background_color_avilable
		return gird_background_color_conflict
	if _grid_item_map.get(grid_id) != null:
		return gird_background_color_taken
	return gird_background_color_empty


func _recalculate_size() -> void:
	var new_size := Vector2(container_columns * base_size, container_rows * base_size)
	if size != new_size:
		size = new_size
	queue_redraw()
