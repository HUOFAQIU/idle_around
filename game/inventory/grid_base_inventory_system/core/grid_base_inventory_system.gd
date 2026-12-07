extends Node

@warning_ignore("unused_signal")
signal sig_inv_item_added(inv_name: String, item_data: ItemData, grids: Array[Vector2i])
@warning_ignore("unused_signal")
signal sig_inv_item_removed(inv_name: String, item_data: ItemData)
@warning_ignore("unused_signal")
signal sig_item_disposed(item_data: ItemData)
@warning_ignore("unused_signal")
signal sig_inv_item_updated(inv_name: String, grid_id: Vector2i)
@warning_ignore("unused_signal")
signal sig_inv_refresh
@warning_ignore("unused_signal")
signal sig_shop_refresh
@warning_ignore("unused_signal")
signal sig_item_focused(item_data: ItemData, container_name: String)
@warning_ignore("unused_signal")
signal sig_item_focus_lost(item_data: ItemData)
@warning_ignore("unused_signal")
signal sig_item_activated(item_data: ItemData)

const DEFAULT_INVENTORY_NAME: String = "Inventory"
const DEFAULT_SHOP_NAME: String = "Shop"

var inventory_service: InventoryService = InventoryService.new()
var shop_service: ShopService = ShopService.new()
var moving_item_service: MovingItemService = MovingItemService.new()
var item_focus_service: ItemFocusService = ItemFocusService.new()

var item_material: ShaderMaterial

var opened_containers: Array[String]

var input_click: String = "inv_click"
var input_quick_move: String = "inv_quick_move"
var input_quick_sell: String = "inv_quick_sell"
var input_use: String = "inv_use"
var input_split: String = "inv_split"


func get_root() -> Node:
	return get_tree().root


func add_item(inv_name: String, item_data: ItemData) -> bool:
	return inventory_service.add_item(inv_name, item_data)


func add_item_instance(inv_name: String, item_data: ItemData) -> bool:
	return inventory_service.add_item_instance(inv_name, item_data)


func add_quick_move_relation(inv_name: String, target_inv_name: String) -> void:
	inventory_service.add_quick_move_relation(inv_name, target_inv_name)


func remove_quick_move_relation(inv_name: String, target_inv_name: String) -> void:
	inventory_service.remove_quick_move_relation(inv_name, target_inv_name)


func has_moving_item() -> bool:
	return moving_item_service.is_dragging()


func has_opened_shop() -> bool:
	for shop_name in ContainerRepository.instance.get_shop_names():
		if opened_containers.has(shop_name):
			return true
	return false
