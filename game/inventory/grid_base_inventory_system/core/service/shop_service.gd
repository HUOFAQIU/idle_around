class_name ShopService
extends BaseContainerService


var _inventory: InventoryService


func _init(inventory: InventoryService) -> void:
	_inventory = inventory


func load_goods(shop: ContainerData, goods: Array[ItemData]) -> void:
	if shop == null:
		return
	for good in goods:
		if good != null:
			shop.add_item(good.make_instance())


func buy(item: ItemData) -> bool:
	if item == null or not item.can_buy():
		return false
	for target in _container_repository.get_inventories():
		if _inventory.add_template(target, item):
			item.cost()
			return true
	return false


func sell_item(item: ItemData) -> bool:
	if item and item.can_sell():
		item.sold()
		return true
	return false
