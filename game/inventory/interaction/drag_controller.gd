class_name DragController
extends RefCounted

signal drag_started(source: ContainerData, item: ItemData)
signal held_changed(item: ItemData, offset: Vector2i, base_size: int)
signal placed(target: ContainerData, item: ItemData)
signal drag_ended
signal restore_failed
signal adjustment_started
signal adjustment_finished

enum State {
	IDLE,
	FROM_CONTAINER,
	DETACHED,
}

var state: State = State.IDLE
var moving_item: ItemData
var moving_item_offset: Vector2i = Vector2i.ZERO
var _inventory: InventoryService
var _shop: ShopService
var _base_size: int = 48
var _origin: DragOrigin
var _is_combat_container: Callable
var _touched_combat_equipment := false


func _init(inventory: InventoryService, shop: ShopService, is_combat_container: Callable) -> void:
	_is_combat_container = is_combat_container
	_inventory = inventory
	_shop = shop


func is_dragging() -> bool:
	return state != State.IDLE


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
	var combat := _is_combat(container)
	_inventory.remove_item_from_container(container, item, true)
	_origin = DragOrigin.new(container, anchor)
	_begin(item, offset, base_size, combat, State.FROM_CONTAINER)
	return true


func split_from(
		container: ContainerData,
		grid: Vector2i,
		offset: Vector2i,
		base_size: int
) -> StackableData:
	if is_dragging() or container == null:
		return null
	var source_item := container.find_item_data_by_grid(grid)
	if source_item == null:
		return null
	var anchor := ContainerData.anchor_of(container.find_grids_by_item_data(source_item))
	var combat := _is_combat(container)
	var part := _inventory.split_at(container, grid)
	if part != null:
		_origin = DragOrigin.new(container, anchor)
		_begin(part, offset, base_size, combat, State.FROM_CONTAINER)
	return part


func begin_detached(item: ItemData, offset: Vector2i, base_size: int) -> void:
	if item == null or is_dragging():
		return
	_origin = null
	_begin(item, offset, base_size, false, State.DETACHED)


func _begin(
		item: ItemData,
		offset: Vector2i,
		base_size: int,
		combat: bool,
		next_state: State
) -> void:
	state = next_state
	moving_item = item
	moving_item_offset = offset
	_base_size = base_size
	if combat:
		_start_adjustment()
	drag_started.emit(_origin.container if _origin != null else null, item)
	held_changed.emit(item, offset, base_size)


func _is_combat(container: ContainerData) -> bool:
	return _is_combat_container.is_valid() and bool(_is_combat_container.call(container))


func _start_adjustment() -> void:
	if not _touched_combat_equipment:
		_touched_combat_equipment = true
		adjustment_started.emit()


func _report_placement(container: ContainerData, item: ItemData) -> void:
	if _is_combat(container):
		_start_adjustment()
	placed.emit(container, item)


func drop_on_container(container: ContainerData, grid_id: Vector2i) -> bool:
	if not is_dragging() or container == null:
		return false
	var item := moving_item
	var anchor := grid_id - moving_item_offset
	match container.drop_state_at(item, anchor, Vector2i.ZERO):
		ContainerData.DropState.PLACE:
			return _drop_place(container, item, anchor)
		ContainerData.DropState.STACK:
			return _drop_stack(container, item as StackableData, anchor)
		ContainerData.DropState.SWAP:
			return _swap(container, anchor)
		_:
			return false


func _drop_place(container: ContainerData, item: ItemData, anchor: Vector2i) -> bool:
	var prev_state := state
	var prev_offset := moving_item_offset
	var prev_origin := _origin
	_clear_held()
	if not _inventory.place(container, item, anchor):
		_restore_held(item, prev_offset, prev_origin, prev_state)
		return false
	_report_placement(container, item)
	_emit_drag_finished()
	return true


func _drop_stack(container: ContainerData, stack: StackableData, anchor: Vector2i) -> bool:
	if stack == null:
		return false
	var amount := stack.current_amount
	if not _inventory.stack_at(container, stack, anchor):
		if stack.current_amount < amount:
			_report_placement(container, stack)
		return false
	_clear_held()
	_report_placement(container, stack)
	_emit_drag_finished()
	return true


func _swap(container: ContainerData, anchor: Vector2i) -> bool:
	var item := moving_item
	var prev_state := state
	var prev_offset := moving_item_offset
	var prev_origin := _origin
	_clear_held()
	var result := _inventory.swap_at(container, item, anchor)
	if result.is_empty():
		_restore_held(item, prev_offset, prev_origin, prev_state)
		return false
	var swapped: ItemData = result["swapped_item"]
	var shape := swapped.get_shape()
	state = State.FROM_CONTAINER
	moving_item = swapped
	moving_item_offset = Vector2i(shape.x >> 1, shape.y >> 1)
	_origin = DragOrigin.new(container, result["origin_anchor"])
	_report_placement(container, item)
	held_changed.emit(moving_item, moving_item_offset, _base_size)
	return true


func sell_dragged() -> bool:
	if not is_dragging():
		return false
	var disposed := moving_item
	if not _shop.sell_item(disposed):
		return false
	finish()
	_inventory.item_disposed.emit(disposed)
	return true


func drop_to_world() -> bool:
	if not is_dragging() or not moving_item.can_drop():
		return false
	var disposed := moving_item
	disposed.drop()
	finish()
	_inventory.item_disposed.emit(disposed)
	return true


func cancel() -> bool:
	if not is_dragging():
		return false
	if _origin == null or not _origin.restore(_inventory, moving_item):
		restore_failed.emit()
		return false
	finish()
	return true


func finish() -> void:
	if not is_dragging():
		return
	_clear_held()
	_emit_drag_finished()


func _clear_held() -> void:
	state = State.IDLE
	moving_item = null
	moving_item_offset = Vector2i.ZERO
	_origin = null


func _restore_held(
		item: ItemData,
		offset: Vector2i,
		origin: DragOrigin,
		prev_state: State
) -> void:
	state = prev_state
	moving_item = item
	moving_item_offset = offset
	_origin = origin


func _emit_drag_finished() -> void:
	var adjusted := _touched_combat_equipment
	_touched_combat_equipment = false
	drag_ended.emit()
	if adjusted:
		adjustment_finished.emit()
