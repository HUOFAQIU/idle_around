extends Node

signal item_rejected_full(item_data: ItemData)

const ContainerIdsScript: GDScript = preload("res://scripts/state/container_ids.gd")
const ContainerSpecsScript: GDScript = preload("res://scripts/state/container_specs.gd")

const PAGE_COUNT: int = ContainerSpecsScript.WAREHOUSE_PAGE_COUNT


func _ready() -> void:
	# why: 在 SaveManager 读档前完成所有常驻容器注册，保证存档回放容器就绪
	ContainerSpecsScript.register_all()


static func page_name(page: int) -> String:
	return ContainerIdsScript.warehouse_page(page)


func get_page_container(page: int) -> ContainerData:
	if page < 0 or page >= PAGE_COUNT:
		return null
	return ContainerRepository.instance.get_container(page_name(page))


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


func add_item(item_data: ItemData) -> bool:
	for page in PAGE_COUNT:
		if GBIS.add_item(page_name(page), item_data):
			return true
	item_rejected_full.emit(item_data)
	return false


func add_item_to_page(page: int, item_data: ItemData) -> bool:
	if page < 0 or page >= PAGE_COUNT:
		return false
	return GBIS.add_item(page_name(page), item_data)


func add_item_instance(item_data: ItemData) -> bool:
	for page in PAGE_COUNT:
		if GBIS.add_item_instance(page_name(page), item_data):
			return true
	item_rejected_full.emit(item_data)
	return false


func add_item_instance_to_page(page: int, item_data: ItemData) -> bool:
	if page < 0 or page >= PAGE_COUNT:
		return false
	return GBIS.add_item_instance(page_name(page), item_data)
