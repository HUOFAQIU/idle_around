extends RefCounted

const Common = preload("res://scripts/test_api/common.gd")
const ContainerIdsScript = preload("res://scripts/state/container_ids.gd")
const ContainerSpecsScript = preload("res://scripts/state/container_specs.gd")


static func add_soul(id: StringName, container: String = "") -> bool:
	var soul := ContentDB.get_soul(id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % id)
		return false
	if container.is_empty():
		return Warehouse.add_item(soul)
	if not has_container(container):
		push_warning("TestAPI：容器不存在 %s" % container)
		return false
	var target := ContainerRepository.instance.get_container(container)
	return GBIS.inventory_service.add_template(target, soul)


static func has_container(container: String) -> bool:
	return ContainerRepository.instance.get_container(container) != null


static func get_container_names() -> PackedStringArray:
	return ContainerRepository.instance.get_all_names()


static func show_shop() -> bool:
	var window := _shop_window()
	if window == null:
		return false
	if not window.visible and not Common.show_window(window):
		return false
	return true


static func shop_add_soul(id: StringName) -> bool:
	var soul := ContentDB.get_soul(id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % id)
		return false
	if not ContainerRepository.instance.has_shop(ContainerIdsScript.SHOP):
		push_warning("TestAPI：商店容器尚未注册，先打开商店窗口")
		return false
	var goods: Array[ItemData] = [soul]
	var shop := ContainerRepository.instance.get_container(ContainerIdsScript.SHOP)
	GBIS.shop_service.load_goods(shop, goods)
	GBIS.sig_inv_refresh.emit()
	return true


static func pick_up_item(container: String, grid_id: Vector2i) -> bool:
	var data := ContainerRepository.instance.get_container(container)
	if data == null:
		return false
	var item := data.find_item_data_by_grid(grid_id)
	if item == null:
		return false
	var origin_grids := data.find_grids_by_item_data(item)
	if origin_grids.is_empty():
		return false
	var anchor := ContainerData.anchor_of(origin_grids)
	return GBIS.drag_controller.pick_from_container(data, grid_id, grid_id - anchor, 32)


static func cancel_moving_item() -> bool:
	return GBIS.drag_controller.cancel()


static func drop_moving_item(container: String, grid_id: Vector2i) -> bool:
	var target := ContainerRepository.instance.get_container(container)
	return GBIS.drag_controller.drop_on_container(target, grid_id)


static func sell_moving_item() -> bool:
	return GBIS.drag_controller.sell_dragged()


static func quick_sell(container: String, grid_id: Vector2i) -> bool:
	var source := ContainerRepository.instance.get_container(container)
	return GBIS.quick_sell_from(source, grid_id)


static func set_warehouse_page(page: int) -> bool:
	var window := _inventory_window()
	if window == null:
		push_warning("TestAPI：找不到仓库窗口")
		return false
	window.set_page(page)
	return true


static func get_warehouse_page() -> int:
	var window := _inventory_window()
	return window.get_page() if window != null else -1


static func show_warehouse_stones() -> bool:
	var window := _inventory_window()
	if window == null:
		push_warning("TestAPI：找不到仓库窗口")
		return false
	window.show_stones_page()
	return true


static func add_item(id: StringName, container: String = "") -> bool:
	var item := ContentDB.get_item(id)
	if item == null:
		push_warning("TestAPI：物品不存在 %s" % id)
		return false
	if container.is_empty():
		return Warehouse.add_item(item)
	if not has_container(container):
		push_warning("TestAPI：容器不存在 %s" % container)
		return false
	var target := ContainerRepository.instance.get_container(container)
	return GBIS.inventory_service.add_template(target, item)


static func add_vessel(id: StringName, container: String = "") -> bool:
	var vessel := ContentDB.get_vessel(id)
	if vessel == null:
		push_warning("TestAPI：魂器不存在 %s" % id)
		return false
	if container.is_empty():
		return Warehouse.add_item(vessel)
	var target := ContainerRepository.instance.get_container(container)
	return GBIS.inventory_service.add_template(target, vessel)


static func equip_vessel(id: StringName) -> bool:
	var vessel := ContentDB.get_vessel(id)
	if vessel == null:
		push_warning("TestAPI：魂器不存在 %s" % id)
		return false
	var grid := ContainerRepository.instance.get_container(ContainerIdsScript.VESSEL_GRID)
	return GBIS.inventory_service.add_template(grid, vessel)


static func vessel_add_soul(soul_id: StringName, vessel_slot: int = 0) -> bool:
	var soul := ContentDB.get_soul(soul_id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % soul_id)
		return false
	var vessel := equipped_vessel(vessel_slot)
	if vessel == null:
		push_warning("TestAPI：魂器网格第 %d 个魂器不存在" % vessel_slot)
		return false
	return GBIS.inventory_service.add_template(vessel.ensure_contents(), soul)


static func get_vessel_contents(vessel_slot: int = 0) -> Array[String]:
	var names: Array[String] = []
	var vessel := equipped_vessel(vessel_slot)
	if vessel == null:
		return names
	for item in vessel.ensure_contents().items:
		if item != null:
			names.append(item.item_name)
	return names


static func get_vessel_ids() -> Array[StringName]:
	return ContentDB.get_vessel_ids()


static func clear_container(container: String) -> void:
	var data := ContainerRepository.instance.get_container(container)
	if data == null:
		return
	data.clear()
	GBIS.sig_inv_refresh.emit()


static func get_container_items(container: String) -> Array[String]:
	var names: Array[String] = []
	var data := ContainerRepository.instance.get_container(container)
	if data == null:
		return names
	for item in data.items:
		if item != null:
			names.append(item.item_name)
	return names


static func validate_container_ids() -> Array[String]:
	var errors: Array[String] = []
	for container_name in ContainerSpecsScript.persistent_container_names():
		if ContainerRepository.instance.get_container(container_name) == null:
			errors.append("容器未注册：%s" % container_name)
	return errors


static func equipped_vessel(vessel_slot: int) -> SoulVesselData:
	var container := ContainerRepository.instance.get_container(ContainerIdsScript.VESSEL_GRID)
	if container == null:
		return null
	var vessels := SoulVesselData.combat_vessels_in(container)
	if vessel_slot < 0 or vessel_slot >= vessels.size():
		return null
	return vessels[vessel_slot]


static func _inventory_window() -> InventoryWindow:
	var window := Common.find_node_in_scene(InventoryWindow) as InventoryWindow
	if window != null:
		return window
	return Common.ensure_panel(&"inventory") as InventoryWindow


static func _shop_window() -> BaseWindow:
	var window := Common.find_node_in_scene(BaseWindow, &"ShopWindow") as BaseWindow
	if window != null:
		return window
	return Common.ensure_panel(&"shop")
