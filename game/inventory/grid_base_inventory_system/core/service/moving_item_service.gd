class_name MovingItemService
extends RefCounted

signal drag_started(item: ItemData)
signal drag_ended

var moving_item: ItemData
var moving_item_offset: Vector2i = Vector2i.ZERO
var _presenter := DragPresenter.new()
var _base_size: int = 48
var _origin: DragOrigin


func is_dragging() -> bool:
	return moving_item != null


func pick_from_grid(
		container_name: String,
		grid_id: Vector2i,
		offset: Vector2i,
		base_size: int
) -> bool:
	var container := ContainerRepository.instance.get_container(container_name)
	return pick_from_container(container, grid_id, offset, base_size)


func pick_from_container(
		container: ContainerData,
		grid_id: Vector2i,
		offset: Vector2i,
		base_size: int
) -> bool:
	if moving_item:
		push_error("Already had moving item.")
		return false
	if container == null:
		return false
	var item_data := container.find_item_data_by_grid(grid_id)
	if item_data == null:
		return false
	GBIS.inventory_service.remove_item_from_container(container, item_data, true)
	_begin(
			item_data,
			offset,
			base_size,
			DragOrigin.from_grid(container.container_name, grid_id - offset, container)
	)
	return true


func begin_detached(item_data: ItemData, offset: Vector2i, base_size: int) -> void:
	if moving_item:
		push_error("Already had moving item.")
		return
	_begin(item_data, offset, base_size, DragOrigin.none())


func drop_on_grid(container_name: String, grid_id: Vector2i) -> bool:
	var container := ContainerRepository.instance.get_container(container_name)
	return drop_on_container(container, grid_id)


func drop_on_container(container: ContainerData, grid_id: Vector2i) -> bool:
	if moving_item == null or container == null:
		return false
	var state := GBIS.inventory_service.drop_state_at_container(
			container,
			moving_item,
			grid_id,
			moving_item_offset
	)
	var placed := false
	match state:
		ContainerData.DropState.PLACE:
			placed = GBIS.inventory_service.place_moving_item_in(container, grid_id)
		ContainerData.DropState.STACK:
			placed = GBIS.inventory_service.stack_moving_item_in(container, grid_id - moving_item_offset)
		ContainerData.DropState.SWAP:
			var swap_result := GBIS.inventory_service.swap_moving_item_in(
					container,
					grid_id,
					moving_item_offset
			)
			if swap_result.is_empty():
				return false
			var swapped: ItemData = swap_result["swapped_item"]
			var swapped_anchor: Vector2i = swap_result["origin_anchor"]
			var swapped_shape := swapped.get_shape()
			var new_offset := Vector2i(swapped_shape.x >> 1, swapped_shape.y >> 1)
			_presenter.end()
			_begin(
					swapped,
					new_offset,
					_base_size,
					DragOrigin.from_grid(container.container_name, swapped_anchor, container)
			)
			return true
		_:
			return false
	if placed:
		finish()
	return placed


func sell_dragged() -> bool:
	if moving_item == null:
		return false
	var disposed := moving_item
	if not GBIS.shop_service.sell_item(disposed):
		return false
	finish()
	GBIS.sig_item_disposed.emit(disposed)
	return true


func drop_to_world() -> bool:
	if moving_item == null or not moving_item.can_drop():
		return false
	var disposed := moving_item
	disposed.drop()
	finish()
	GBIS.sig_item_disposed.emit(disposed)
	return true


func cancel() -> bool:
	if moving_item == null or _origin == null:
		return false
	var restored := false
	match _origin.kind:
		DragOrigin.Kind.GRID:
			if _origin.container != null:
				restored = GBIS.inventory_service.restore_to_container(
						_origin.container,
						_origin.grid,
						moving_item
				)
			else:
				restored = GBIS.inventory_service.restore_to_grid(
						_origin.container_name,
						_origin.grid,
						moving_item
				)
	if not restored:
		return false
	finish()
	return true


func finish() -> void:
	_presenter.end()
	moving_item = null
	moving_item_offset = Vector2i.ZERO
	_origin = null
	drag_ended.emit()


func apply_stack_style(
		base_size: int,
		font: Font,
		font_size: int,
		margin: int,
		color: Color
) -> void:
	_presenter.apply_stack_style(base_size, font, font_size, margin, color)


func set_drag_base_size(base_size: int) -> void:
	_presenter.set_base_size(base_size)


func register_drop_area(area: DropAreaView) -> void:
	_presenter.register_drop_area(area)


func _begin(item_data: ItemData, offset: Vector2i, base_size: int, origin: DragOrigin) -> void:
	moving_item = item_data
	moving_item_offset = offset
	_base_size = base_size
	_origin = origin
	_presenter.begin(item_data, offset, base_size)
	drag_started.emit(item_data)
