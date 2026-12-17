class_name InventoryService
extends BaseContainerService

signal item_added(container_name: String, item: ItemData, grids: Array[Vector2i])
signal item_removed(container_name: String, item: ItemData)
signal item_updated(container_name: String, grid: Vector2i)
signal item_activated(item: ItemData)
signal item_disposed(item: ItemData)


func add_template(container: ContainerData, template: ItemData) -> bool:
	if container == null or template == null:
		return false
	return add_instance(container, template.make_instance())


func add_instance(container: ContainerData, item_data: ItemData) -> bool:
	if container == null or item_data == null or container.has_item(item_data):
		return false
	if item_data is StackableData and _merge_stacks(container, item_data):
		return true
	var grids := container.add_item(item_data)
	if not grids.is_empty():
		item_added.emit(container.container_name, item_data, grids)
		return true
	return false


func _merge_stacks(container: ContainerData, incoming: StackableData) -> bool:
	for item in container.find_item_data_by_item_name(incoming.item_name):
		if not item is StackableData or item.is_full():
			continue
		if not container.can_accept(incoming, item):
			continue
		incoming.current_amount = item.add_amount(incoming.current_amount)
		var anchor := ContainerData.anchor_of(container.find_grids_by_item_data(item))
		container.notify_item_updated(anchor)
		item_updated.emit(container.container_name, anchor)
		if incoming.current_amount <= 0:
			return true
		incoming.sig_refresh.emit()
	return false


func place(container: ContainerData, item: ItemData, anchor: Vector2i) -> bool:
	if container == null or item == null:
		return false
	var grids := container.try_add_to_grid(item, anchor)
	if grids.is_empty():
		return false
	item_added.emit(container.container_name, item, grids)
	return true


func stack_at(container: ContainerData, moving: StackableData, anchor: Vector2i) -> bool:
	if container == null or moving == null:
		return false
	if container.drop_state_at(moving, anchor, Vector2i.ZERO) != ContainerData.DropState.STACK:
		return false
	var target := container.find_item_data_by_grid(anchor) as StackableData
	moving.current_amount = target.add_amount(moving.current_amount)
	if moving.current_amount > 0:
		moving.sig_refresh.emit()
	container.notify_item_updated(anchor)
	item_updated.emit(container.container_name, anchor)
	return moving.current_amount == 0


func swap_at(container: ContainerData, moving: ItemData, anchor: Vector2i) -> Dictionary:
	if container == null or moving == null:
		return {}
	var target := container.find_swap_target(moving, anchor, Vector2i.ZERO)
	if target == null:
		return {}
	var target_anchor := ContainerData.anchor_of(container.find_grids_by_item_data(target))
	remove_item_from_container(container, target, true)
	if not place(container, moving, anchor):
		restore_to_container(container, target_anchor, target)
		return {}
	return {
		"swapped_item": target,
		"origin_anchor": target_anchor,
	}


func restore_to_container(container: ContainerData, grid: Vector2i, moving: ItemData) -> bool:
	if container == null or moving == null:
		return false
	if not container.can_fit_with_stacks(moving):
		return false

	if place(container, moving, grid):
		return true
	if moving is StackableData and stack_at(container, moving, grid):
		return true
	return add_instance(container, moving)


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
			item_updated.emit(container.container_name, grid_id)
		return true
	elif item_data.activate():
		item_activated.emit(item_data)
		return true
	return false


func split_at(container: ContainerData, grid: Vector2i) -> StackableData:
	if container == null:
		return null
	var stack := container.find_item_data_by_grid(grid) as StackableData
	if stack == null or stack.stack_size <= 1 or stack.current_amount <= 1:
		return null
	var part := stack.make_instance() as StackableData
	part.current_amount = stack.current_amount
	stack.current_amount >>= 1
	part.current_amount -= stack.current_amount
	container.notify_item_updated(grid)
	item_updated.emit(container.container_name, grid)
	return part


func transfer(source: ContainerData, target: ContainerData, grid: Vector2i) -> bool:
	if source == null or target == null or source == target:
		return false
	var item := source.find_item_data_by_grid(grid)
	if item == null:
		return false
	var before_amount := (item as StackableData).current_amount if item is StackableData else 0
	if add_instance(target, item):
		remove_item_from_container(source, item, true)
		return true
	if item is StackableData and (item as StackableData).current_amount < before_amount:
		source.notify_item_updated(grid)
		item_updated.emit(source.container_name, grid)
	return false


func remove_item_from_container(
		container: ContainerData,
		item_data: ItemData,
		is_transfer: bool = false
) -> void:
	if container != null and container.remove_item(item_data):
		item_removed.emit(container.container_name, item_data)
		if not is_transfer:
			item_disposed.emit(item_data)
