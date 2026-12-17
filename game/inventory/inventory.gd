extends Node

signal adjustment_started
signal adjustment_finished(quick: bool)
signal sig_inv_item_added(inv_name: String, item_data: ItemData, grids: Array[Vector2i])
signal sig_inv_item_removed(inv_name: String, item_data: ItemData)
signal sig_item_disposed(item_data: ItemData)
signal sig_inv_item_updated(inv_name: String, grid_id: Vector2i)
@warning_ignore("unused_signal")
signal sig_inv_refresh
signal sig_item_focused(item_data: ItemData, container_name: String)
signal sig_item_focus_lost(item_data: ItemData)
signal sig_item_activated(item_data: ItemData)

var combat_container_query: Callable
var inventory_service: InventoryService = InventoryService.new()
var shop_service := ShopService.new(inventory_service)
var drag_controller := DragController.new(
		inventory_service, shop_service, _is_combat_container
)
var drag_presenter := DragPresenter.new()
var item_focus_service := ItemFocusService.new(drag_controller)

var opened_containers: Array[String]

var input_click: String = "inv_click"
var input_quick_move: String = "inv_quick_move"
var input_quick_sell: String = "inv_quick_sell"
var input_use: String = "inv_use"
var input_split: String = "inv_split"


func _init() -> void:
	inventory_service.item_added.connect(sig_inv_item_added.emit)
	inventory_service.item_removed.connect(sig_inv_item_removed.emit)
	inventory_service.item_updated.connect(sig_inv_item_updated.emit)
	inventory_service.item_disposed.connect(sig_item_disposed.emit)
	inventory_service.item_activated.connect(sig_item_activated.emit)
	item_focus_service.focused.connect(sig_item_focused.emit)
	item_focus_service.focus_lost.connect(sig_item_focus_lost.emit)
	drag_controller.adjustment_started.connect(adjustment_started.emit)
	drag_controller.adjustment_finished.connect(adjustment_finished.emit.bind(false))
	drag_controller.held_changed.connect(drag_presenter.begin)
	drag_controller.drag_ended.connect(drag_presenter.end)


func _is_combat_container(container: ContainerData) -> bool:
	return combat_container_query.is_valid() and combat_container_query.call(container)


func quick_move_from(source: ContainerData, grid: Vector2i) -> bool:
	if source == null or has_moving_item():
		return false
	var item := source.find_item_data_by_grid(grid)
	var before_amount := _stack_amount(item)
	var combat := _is_combat_container(source)
	var partial_combat := false
	for target in ContainerRepository.instance.get_quick_move_targets(source):
		if not opened_containers.has(target.container_name):
			continue
		var moved := inventory_service.transfer(source, target, grid)
		var touches_combat := combat or _is_combat_container(target)
		if moved:
			_emit_quick_adjustment(touches_combat)
			return true
		partial_combat = partial_combat or (_stack_amount(item) < before_amount and touches_combat)
	_emit_quick_adjustment(partial_combat)
	return false


func _emit_quick_adjustment(should_emit: bool) -> void:
	if should_emit:
		adjustment_finished.emit(true)


func _stack_amount(item: ItemData) -> int:
	return (item as StackableData).current_amount if item is StackableData else 0


func quick_sell_from(source: ContainerData, grid: Vector2i) -> bool:
	if source == null or not opened_containers.has(source.container_name) or not has_opened_shop():
		return false
	var item := source.find_item_data_by_grid(grid)
	var combat := _is_combat_container(source)
	if has_moving_item() or not shop_service.sell_item(item):
		return false
	inventory_service.remove_item_from_container(source, item)
	if combat:
		adjustment_finished.emit(true)
	return true


func has_moving_item() -> bool:
	return drag_controller.is_dragging()


func has_opened_shop() -> bool:
	for shop_name in ContainerRepository.instance.get_shop_names():
		if opened_containers.has(shop_name):
			return true
	return false
