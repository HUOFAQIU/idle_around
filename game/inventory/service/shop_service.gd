class_name ShopService
extends BaseContainerService


var delivery_targets: Callable
var _inventory: InventoryService


func _init(inventory: InventoryService) -> void:
	_inventory = inventory


func load_goods(shop: ContainerData, goods: Array[ItemData]) -> void:
	if shop == null:
		return
	for good in goods:
		if good != null:
			shop.add_item(good.make_instance())


func can_deliver(item: ItemData, targets: Array[ContainerData] = []) -> bool:
	return _first_delivery_target(item, _resolve_targets(targets)) != null


func buy(item: ItemData, targets: Array[ContainerData] = []) -> bool:
	if item == null or not item.can_buy():
		return false
	var target := _first_delivery_target(item, _resolve_targets(targets))
	if target == null:
		return false
	if not _inventory.add_template(target, item):
		return false
	item.cost()
	return true


func deliver_from(
		source: ContainerData, item: ItemData, targets: Array[ContainerData] = []
) -> bool:
	if source == null or item == null or not source.has_item(item):
		return false
	var target := _first_delivery_target(item, _resolve_targets(targets), source)
	if target == null:
		return false
	var anchor := ContainerData.anchor_of(source.find_grids_by_item_data(item))
	_inventory.remove_item_from_container(source, item, true)
	if _inventory.add_instance(target, item):
		return true
	_inventory.restore_to_container(source, anchor, item)
	return false


func sell_item(item: ItemData) -> bool:
	if item and item.can_sell():
		item.sold()
		return true
	return false


func _resolve_targets(targets: Array[ContainerData]) -> Array[ContainerData]:
	if not targets.is_empty():
		return targets
	if delivery_targets.is_valid():
		var resolved: Array[ContainerData] = []
		for candidate in delivery_targets.call():
			if candidate is ContainerData:
				resolved.append(candidate as ContainerData)
		return resolved
	return _container_repository.get_inventories()


func _first_delivery_target(
		item: ItemData,
		targets: Array[ContainerData],
		excluded: ContainerData = null
) -> ContainerData:
	if item == null:
		return null
	for target in targets:
		if target == null or target == excluded:
			continue
		if target.can_fit_with_stacks(item):
			return target
	return null
