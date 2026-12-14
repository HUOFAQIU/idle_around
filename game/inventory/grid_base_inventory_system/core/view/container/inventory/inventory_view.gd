@tool
extends BaseContainerView
class_name InventoryView

## 允许存放的物品大类，如果背包名字重复，可存放的物品大类需要一样
@export_enum("ITEM", "SOUL", "VESSEL", "MAP") var avilable_types: Array[String] = []
## 魂器类型限制（NONE = 不限制；角色魂器网格用 COMBAT）
@export_enum("NONE", "COMBAT", "TOOL") var vessel_kind: String = "NONE"
## 最多物品件数；0 = 不限制（角色魂器网格不设）
@export var max_items: int = 0
## 是否在 _ready 时注册容器。魂器窗口这种运行时才绑定数据源的视图设为 false，
## 避免在仓库/商店里留下一个看不见的占位容器。
@export var auto_register: bool = true


func bind(container: ContainerData) -> void:
	if (
			_bound_container == container
			and container != null
			and container_name == container.container_name
	):
		mark_dirty()
		return
	var old_container_name := container_name
	var was_visible := is_visible_in_tree()
	GBIS.item_focus_service.item_lose_focus()
	_disconnect_bound_container()
	_bound_container = container
	if _bound_container != null:
		container_name = _bound_container.container_name
		_sync_from_container(_bound_container)
		_connect_bound_container(_bound_container)
	_clear_inv()
	if not old_container_name.is_empty():
		GBIS.opened_containers.erase(old_container_name)
	if (
			was_visible
			and not container_name.is_empty()
			and not GBIS.opened_containers.has(container_name)
	):
		GBIS.opened_containers.append(container_name)
	mark_dirty()


func grid_hover(grid_id: Vector2i) -> void:
	_handle_grid_hover(grid_id, true)


func grid_lose_hover(grid_id: Vector2i) -> void:
	_handle_grid_hover(grid_id, false)


func _handle_grid_hover(grid_id: Vector2i, is_hover: bool) -> void:
	var container := _container_data()
	if container == null:
		return
	if not GBIS.moving_item_service.is_dragging():
		var data := container.find_item_data_by_grid(grid_id)
		if data:
			if is_hover:
				GBIS.item_focus_service.focus_item(data, container.container_name)
			else:
				GBIS.item_focus_service.item_lose_focus()
		return

	if is_hover:
		_apply_drag_ghost_style()
	var moving_item_offset := GBIS.moving_item_service.moving_item_offset
	var moving_item := GBIS.moving_item_service.moving_item
	var grids := _get_grids_by_shape(grid_id - moving_item_offset, moving_item.get_shape())

	_preview_cells.clear()
	if is_hover:
		var state := container.drop_state_at(moving_item, grid_id, moving_item_offset)
		var cell_state := (
				CellState.AVILABLE
				if state != ContainerData.DropState.BLOCKED
				else CellState.CONFLICT
		)
		for grid in grids:
			_preview_cells[grid] = cell_state
	queue_redraw()


func _handle_grid_input(grid_id: Vector2i, event: InputEvent) -> void:
	var container := _container_data()
	if container == null:
		return
	GBIS.item_focus_service.item_lose_focus()
	var offset: Vector2i = _cell_offset_map.get(grid_id, Vector2i.ZERO)
	if event.is_action_pressed(GBIS.input_click):
		handle_grid_click(grid_id, offset, base_size)
		return
	if _grid_item_map.get(grid_id) == null:
		return
	if event.is_action_pressed(GBIS.input_quick_move):
		GBIS.inventory_service.quick_move_from(container, grid_id)
	elif event.is_action_pressed(GBIS.input_quick_sell):
		GBIS.inventory_service.quick_sell_from(container, grid_id)
	elif event.is_action_pressed(GBIS.input_use):
		GBIS.inventory_service.use_item_in(container, grid_id)
	elif event.is_action_pressed(GBIS.input_split) and not GBIS.moving_item_service.is_dragging():
		GBIS.inventory_service.split_item_in(container, grid_id, offset, base_size)


func handle_grid_click(grid_id: Vector2i, offset: Vector2i, pick_base_size: int) -> void:
	var container := _container_data()
	if container == null:
		return
	var moving := GBIS.moving_item_service
	if moving.is_dragging():
		moving.drop_on_container(container, grid_id)
	elif _grid_item_map.get(grid_id) != null:
		moving.pick_from_container(container, grid_id, offset, pick_base_size)
	grid_hover(grid_id)


func change_data_source(new_container_name: String) -> void:
	if new_container_name == container_name and _bound_container != null:
		return
	var ret := _resolve_or_register_container(new_container_name)
	bind(ret)


func _ready() -> void:
	if Engine.is_editor_hint():
		call_deferred("_recalculate_size")
		return

	if not container_name:
		push_error("Inventory must have a name.")
		return

	mouse_filter = Control.MOUSE_FILTER_STOP
	_init_item_container()
	mouse_exited.connect(_on_mouse_exited)
	GBIS.sig_inv_refresh.connect(mark_dirty)
	GBIS.moving_item_service.drag_ended.connect(_on_drag_ended)
	visibility_changed.connect(_on_visible_changed)

	if not stack_num_font:
		stack_num_font = get_theme_font("font")

	if auto_register:
		var ret := _resolve_or_register_container(container_name)
		bind(ret)
	else:
		mark_dirty()


func _enter_tree() -> void:
	if not Engine.is_editor_hint() and _bound_container != null:
		_connect_bound_container(_bound_container)


func _exit_tree() -> void:
	_disconnect_bound_container()


func _input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if not is_visible_in_tree():
		return
	if not event.is_action_pressed(GBIS.input_use):
		return
	if not GBIS.has_moving_item():
		return
	if GBIS.moving_item_service.cancel():
		get_viewport().set_input_as_handled()


func _on_drag_ended() -> void:
	if not _preview_cells.is_empty():
		_preview_cells.clear()
		queue_redraw()


func _on_bound_item_added(item_data: ItemData, grids: Array[Vector2i]) -> void:
	if not is_visible_in_tree():
		mark_dirty()
		return
	if grids.is_empty():
		return
	var item := _draw_item(item_data, grids[0])
	_items.append(item)
	_data_item_map[item_data] = item
	_item_grids_map[item] = grids
	for grid in grids:
		_cell_offset_map[grid] = grid - grids[0]
		_grid_item_map[grid] = item
	queue_redraw()
	items_changed.emit()


func _on_bound_item_removed(item_data: ItemData) -> void:
	if not is_visible_in_tree():
		mark_dirty()
		return
	for i in range(_items.size() - 1, -1, -1):
		var item := _items[i]
		if item.data == item_data:
			var grids: Array = _item_grids_map[item]
			for grid in grids:
				_cell_offset_map.erase(grid)
				_grid_item_map[grid] = null
			_data_item_map.erase(item_data)
			_item_grids_map.erase(item)
			item.queue_free()
			_items.remove_at(i)
			break
	queue_redraw()
	items_changed.emit()


func _on_bound_item_updated(grid_id: Vector2i) -> void:
	if not is_visible_in_tree():
		mark_dirty()
		return
	var item_view := _grid_item_map.get(grid_id) as ItemView
	if item_view != null:
		item_view.queue_redraw()


func _connect_bound_container(container: ContainerData) -> void:
	if container == null:
		return
	if not container.item_added.is_connected(_on_bound_item_added):
		container.item_added.connect(_on_bound_item_added)
	if not container.item_removed.is_connected(_on_bound_item_removed):
		container.item_removed.connect(_on_bound_item_removed)
	if not container.item_updated.is_connected(_on_bound_item_updated):
		container.item_updated.connect(_on_bound_item_updated)
	if not container.cleared.is_connected(mark_dirty):
		container.cleared.connect(mark_dirty)


func _disconnect_bound_container() -> void:
	if _bound_container == null:
		return
	if _bound_container.item_added.is_connected(_on_bound_item_added):
		_bound_container.item_added.disconnect(_on_bound_item_added)
	if _bound_container.item_removed.is_connected(_on_bound_item_removed):
		_bound_container.item_removed.disconnect(_on_bound_item_removed)
	if _bound_container.item_updated.is_connected(_on_bound_item_updated):
		_bound_container.item_updated.disconnect(_on_bound_item_updated)
	if _bound_container.cleared.is_connected(mark_dirty):
		_bound_container.cleared.disconnect(mark_dirty)


func _resolve_or_register_container(target_name: String) -> ContainerData:
	var existing := GBIS.inventory_service.get_container(target_name)
	if existing != null:
		return existing
	var created := GBIS.inventory_service.regist(
			target_name,
			container_columns,
			container_rows,
			false,
			avilable_types
	)
	created.vessel_kind = "" if vessel_kind == "NONE" else vessel_kind
	created.max_items = max_items
	return created


func _sync_from_container(data: ContainerData) -> void:
	avilable_types = data.avilable_types
	vessel_kind = "NONE" if data.vessel_kind.is_empty() else data.vessel_kind
	max_items = data.max_items
	container_columns = data.columns
	container_rows = data.rows
