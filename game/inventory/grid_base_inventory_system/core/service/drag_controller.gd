class_name DragController
extends RefCounted

signal drag_started(source: ContainerData, item: ItemData)
signal held_changed(item: ItemData, offset: Vector2i, base_size: int)
signal placed(target: ContainerData, item: ItemData)
signal drag_ended
signal restore_failed

var moving_item: ItemData
var moving_item_offset: Vector2i = Vector2i.ZERO
var _inventory: InventoryService
var _shop: ShopService
var _base_size: int = 48
var _origin: DragOrigin


func _init(inventory: InventoryService, shop: ShopService) -> void:
	_inventory = inventory
	_shop = shop


func is_dragging() -> bool:
	return moving_item != null


func pick_from_container(
		container: ContainerData,
		grid_id: Vector2i,
		offset: Vector2i,
		base_size: int
) -> bool:
	if is_dragging() or container == null:
		return false
	var item := container.find_item_data_by_grid(grid_id)
	if item == null:
		return false
	var anchor := ContainerData.anchor_of(container.find_grids_by_item_data(item))
	_origin = DragOrigin.new(container, anchor)
	_inventory.remove_item_from_container(container, item, true)
	_begin(item, offset, base_size)
	return true


func split_from(
		container: ContainerData,
		grid: Vector2i,
		offset: Vector2i,
		base_size: int
) -> StackableData:
	if is_dragging() or container == null:
		return null
	var part := _inventory.split_at(container, grid)
	if part != null:
		_origin = DragOrigin.new(container, grid - offset)
		_begin(part, offset, base_size)
	return part


func begin_detached(item: ItemData, offset: Vector2i, base_size: int) -> void:
	if item == null or is_dragging():
		return
	_origin = null
	_begin(item, offset, base_size)


func _begin(item: ItemData, offset: Vector2i, base_size: int) -> void:
	moving_item = item
	moving_item_offset = offset
	_base_size = base_size
	drag_started.emit(_origin.container if _origin != null else null, item)
	held_changed.emit(item, offset, base_size)


func drop_on_container(container: ContainerData, grid_id: Vector2i) -> bool:
	if moving_item == null or container == null:
		return false
	var item := moving_item
	var anchor := grid_id - moving_item_offset
	match container.drop_state_at(item, anchor, Vector2i.ZERO):
		ContainerData.DropState.PLACE:
			if not _inventory.place(container, item, anchor):
				return false
		ContainerData.DropState.STACK:
			var stack := item as StackableData
			var amount := stack.current_amount
			if not _inventory.stack_at(container, stack, anchor):
				if stack.current_amount < amount:
					placed.emit(container, item)
				return false
		ContainerData.DropState.SWAP:
			return _swap(container, anchor)
		_:
			return false
	placed.emit(container, item)
	finish()
	return true


func _swap(container: ContainerData, anchor: Vector2i) -> bool:
	var item := moving_item
	var result := _inventory.swap_at(container, item, anchor)
	if result.is_empty():
		return false
	moving_item = result["swapped_item"]
	var shape := moving_item.get_shape()
	moving_item_offset = Vector2i(shape.x >> 1, shape.y >> 1)
	_origin = DragOrigin.new(container, result["origin_anchor"])
	placed.emit(container, item)
	held_changed.emit(moving_item, moving_item_offset, _base_size)
	return true


func sell_dragged() -> bool:
	if moving_item == null:
		return false
	var disposed := moving_item
	if not _shop.sell_item(disposed):
		return false
	finish()
	_inventory.item_disposed.emit(disposed)
	return true


func drop_to_world() -> bool:
	if moving_item == null or not moving_item.can_drop():
		return false
	var disposed := moving_item
	disposed.drop()
	finish()
	_inventory.item_disposed.emit(disposed)
	return true


func cancel() -> bool:
	if moving_item == null:
		return false
	if _origin == null or not _origin.restore(_inventory, moving_item):
		restore_failed.emit()
		return false
	finish()
	return true


func finish() -> void:
	if moving_item == null:
		return
	moving_item = null
	moving_item_offset = Vector2i.ZERO
	_origin = null
	drag_ended.emit()
