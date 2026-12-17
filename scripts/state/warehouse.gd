extends Node

signal item_rejected_full(item_data: ItemData)

const ContainerIdsScript: GDScript = preload("res://game/inventory/model/container_ids.gd")
const ContainerSpecsScript: GDScript = preload("res://scripts/state/container_specs.gd")

const PAGE_COUNT: int = ContainerSpecsScript.WAREHOUSE_PAGE_COUNT


func _ready() -> void:
	# why: 在 SaveManager 读档前完成所有常驻容器注册，保证存档回放容器就绪
	ContainerSpecsScript.register_all()
	Inventory.combat_container_query = Equipment.is_combat_container
	Inventory.shop_service.delivery_targets = get_page_containers
	var repo := ContainerRepository.instance
	var grid := Equipment.vessel_grid()
	for page in PAGE_COUNT:
		var bag := get_page_container(page)
		repo.add_quick_move_relation(bag.container_name, grid.container_name)
		repo.add_quick_move_relation(grid.container_name, bag.container_name)


func get_page_container(page: int) -> ContainerData:
	if page < 0 or page >= PAGE_COUNT:
		return null
	return ContainerRepository.instance.get_container(ContainerIdsScript.warehouse_page(page))


func get_page_containers() -> Array[ContainerData]:
	var result: Array[ContainerData] = []
	for page in PAGE_COUNT:
		var container := get_page_container(page)
		if container != null:
			result.append(container)
	return result


func get_all_items() -> Array[ItemData]:
	var result: Array[ItemData] = []
	for page in PAGE_COUNT:
		var container := get_page_container(page)
		if container != null:
			result.append_array(container.items)
	return result


func find_item_page(item_data: ItemData) -> int:
	if item_data == null:
		return -1
	for page in PAGE_COUNT:
		var container := get_page_container(page)
		if container != null and container.items.has(item_data):
			return page
	return -1


func has_space_for(item_data: ItemData) -> bool:
	if item_data == null:
		return false
	for page in PAGE_COUNT:
		var container := get_page_container(page)
		if container != null and container.can_fit(item_data):
			return true
	return false


func add_item(template: ItemData) -> bool:
	return template != null and add_item_instance(template.make_instance())


func add_item_to_page(page: int, template: ItemData) -> bool:
	return Inventory.inventory_service.add_template(get_page_container(page), template)


func add_item_instance(item_data: ItemData) -> bool:
	for page in PAGE_COUNT:
		if add_item_instance_to_page(page, item_data):
			return true
	item_rejected_full.emit(item_data)
	return false


func add_item_instance_to_page(page: int, item_data: ItemData) -> bool:
	return Inventory.inventory_service.add_instance(get_page_container(page), item_data)
