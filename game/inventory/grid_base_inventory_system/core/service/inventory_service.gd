class_name InventoryService
extends BaseContainerService


func add_item(inv_name: String, item_data: ItemData) -> bool:
	if item_data == null:
		return false
	return add_item_instance(inv_name, item_data.make_instance())


func add_item_instance(inv_name: String, item_data: ItemData) -> bool:
	return add_item_instance_to(_container_repository.get_container(inv_name), item_data)


func add_item_instance_to(container: ContainerData, item_data: ItemData) -> bool:
	if container == null or item_data == null:
		return false
	if item_data is StackableData:
		if item_data.current_amount > item_data.stack_size:
			item_data.current_amount = item_data.stack_size
		var items := container.find_item_data_by_item_name(item_data.item_name)
		for item in items:
			if not item.is_full():
				item_data.current_amount = item.add_amount(item_data.current_amount)
				var new_item_grids := container.find_grids_by_item_data(item)
				assert(not new_item_grids.is_empty())
				container.notify_item_updated(new_item_grids[0])
				GBIS.sig_inv_item_updated.emit(container.container_name, new_item_grids[0])
				if item_data.current_amount <= 0:
					return true
	var grids := container.add_item(item_data)
	if not grids.is_empty():
		GBIS.sig_inv_item_added.emit(container.container_name, item_data, grids)
		return true
	return false


func drop_state_at(
		container_name: String,
		item_data: ItemData,
		hovered_grid: Vector2i,
		grab_offset: Vector2i
) -> ContainerData.DropState:
	return drop_state_at_container(
			_container_repository.get_container(container_name),
			item_data,
			hovered_grid,
			grab_offset
	)


func drop_state_at_container(
		container: ContainerData,
		item_data: ItemData,
		hovered_grid: Vector2i,
		grab_offset: Vector2i
) -> ContainerData.DropState:
	if container == null or item_data == null:
		return ContainerData.DropState.BLOCKED
	return container.drop_state_at(item_data, hovered_grid, grab_offset)


func stack_moving_item(inv_name: String, anchor_grid: Vector2i) -> bool:
	return stack_moving_item_in(_container_repository.get_container(inv_name), anchor_grid)


func stack_moving_item_in(container: ContainerData, anchor_grid: Vector2i) -> bool:
	var moving := GBIS.moving_item_service.moving_item
	if container == null or moving == null:
		return false
	var stackable := container.find_item_data_by_grid(anchor_grid) as StackableData
	if stackable == null or stackable.item_name != moving.item_name:
		return false
	var amount_left := stackable.add_amount(moving.current_amount)
	if amount_left > 0:
		moving.current_amount = amount_left
		moving.sig_refresh.emit()
	container.notify_item_updated(anchor_grid)
	GBIS.sig_inv_item_updated.emit(container.container_name, anchor_grid)
	return amount_left <= 0


func place_moving_item(inv_name: String, grid_id: Vector2i) -> bool:
	return place_to(inv_name, GBIS.moving_item_service.moving_item, grid_id)


func place_moving_item_in(container: ContainerData, grid_id: Vector2i) -> bool:
	return place_to_container(container, GBIS.moving_item_service.moving_item, grid_id)


func swap_moving_item_in(
		container: ContainerData,
		grid_id: Vector2i,
		grab_offset: Vector2i
) -> Dictionary:
	var moving := GBIS.moving_item_service.moving_item
	if container == null or moving == null:
		return {}
	var target := container.find_swap_target(moving, grid_id, grab_offset)
	if target == null:
		return {}
	var target_grids := container.find_grids_by_item_data(target)
	var target_anchor := (
			ContainerData.anchor_of(target_grids)
			if not target_grids.is_empty()
			else grid_id
	)
	remove_item_from_container(container, target, true)
	var placed_grids := container.try_add_to_grid(moving, grid_id - grab_offset)
	if placed_grids.is_empty():
		restore_to_container(container, target_anchor, target)
		return {}
	GBIS.sig_inv_item_added.emit(container.container_name, moving, placed_grids)
	return {
		"swapped_item": target,
		"origin_anchor": target_anchor,
	}


func restore_to_grid(container_name: String, grid: Vector2i, moving: ItemData) -> bool:
	return restore_to_container(_container_repository.get_container(container_name), grid, moving)


func restore_to_container(container: ContainerData, grid: Vector2i, moving: ItemData) -> bool:
	if container == null or moving == null:
		return false

	var grids := container.try_add_to_grid(moving, grid)
	if grids.is_empty():
		grids = container.add_item(moving)
	if grids.is_empty():
		push_warning("背包：取消拿起失败，%s 已没有空位" % container.container_name)
		return false

	GBIS.sig_inv_item_added.emit(container.container_name, moving, grids)
	return true


func use_item(inv_name: String, grid_id: Vector2i) -> bool:
	return use_item_in(_container_repository.get_container(inv_name), grid_id)


func use_item_in(container: ContainerData, grid_id: Vector2i) -> bool:
	if container == null:
		return false
	var item_data := container.find_item_data_by_grid(grid_id)
	if item_data == null:
		return false
	if item_data is ConsumableData:
		if item_data.use():
			remove_item_from_container(container, item_data)
		else:
			container.notify_item_updated(grid_id)
			GBIS.sig_inv_item_updated.emit(container.container_name, grid_id)
		return true
	elif item_data.activate():
		GBIS.sig_item_activated.emit(item_data)
		return true
	return false


func split_item(inv_name: String, grid_id: Vector2i, offset: Vector2i, base_size: int) -> ItemData:
	return split_item_in(_container_repository.get_container(inv_name), grid_id, offset, base_size)


func split_item_in(
		container: ContainerData,
		grid_id: Vector2i,
		offset: Vector2i,
		base_size: int
) -> ItemData:
	if container == null:
		return null
	var item := container.find_item_data_by_grid(grid_id)
	if item and item is StackableData and item.stack_size > 1 and item.current_amount > 1:
		var origin_amount: int = item.current_amount
		var new_amount_1: int = origin_amount >> 1
		var new_amount_2: int = origin_amount - new_amount_1
		item.current_amount = new_amount_1
		container.notify_item_updated(grid_id)
		GBIS.sig_inv_item_updated.emit(container.container_name, grid_id)

		var new_item: ItemData = item.duplicate()
		new_item.current_amount = new_amount_2
		GBIS.moving_item_service.begin_detached(new_item, offset, base_size)
		return new_item
	return null


func quick_move(inv_name: String, grid_id: Vector2i) -> void:
	quick_move_from(_container_repository.get_container(inv_name), grid_id)


func quick_move_from(container: ContainerData, grid_id: Vector2i) -> void:
	if container == null:
		return
	var target_inventories := _container_repository.get_quick_move_relations(container.container_name)
	var item_to_move := container.find_item_data_by_grid(grid_id)
	if target_inventories.is_empty() or item_to_move == null:
		return
	for target_container in target_inventories:
		if not GBIS.opened_containers.has(target_container):
			continue
		if add_item_instance(target_container, item_to_move):
			remove_item_from_container(container, item_to_move, true)
			break
		elif item_to_move is StackableData:
			container.notify_item_updated(grid_id)
			GBIS.sig_inv_item_updated.emit(container.container_name, grid_id)


func quick_sell(inv_name: String, grid_id: Vector2i) -> bool:
	return quick_sell_from(_container_repository.get_container(inv_name), grid_id)


func quick_sell_from(container: ContainerData, grid_id: Vector2i) -> bool:
	if container == null:
		return false
	if not GBIS.opened_containers.has(container.container_name) or not GBIS.has_opened_shop():
		return false
	var item := container.find_item_data_by_grid(grid_id)
	if item == null:
		return false
	if not GBIS.shop_service.sell_item(item):
		return false
	remove_item_from_container(container, item)
	return true


func add_quick_move_relation(inv_name: String, target_inv_name: String) -> void:
	_container_repository.add_quick_move_relation(inv_name, target_inv_name)


func remove_quick_move_relation(inv_name: String, target_inv_name: String) -> void:
	_container_repository.remove_quick_move_relation(inv_name, target_inv_name)


func remove_item_by_data(inv_name: String, item_data: ItemData) -> void:
	remove_item_from_container(_container_repository.get_container(inv_name), item_data)


func remove_item_from_container(
		container: ContainerData,
		item_data: ItemData,
		is_transfer: bool = false
) -> void:
	if container != null and container.remove_item(item_data):
		GBIS.sig_inv_item_removed.emit(container.container_name, item_data)
		if not is_transfer:
			GBIS.sig_item_disposed.emit(item_data)


func get_container(container_name: String) -> ContainerData:
	if _container_repository.has_inventory(container_name):
		return _container_repository.get_container(container_name)
	return null
