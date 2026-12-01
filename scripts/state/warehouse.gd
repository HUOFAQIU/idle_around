extends Node

const CONTAINER_IDS: GDScript = preload("res://scripts/state/container_ids.gd")
const CONTAINER_SPECS: GDScript = preload("res://scripts/state/container_specs.gd")

const PAGE_COUNT: int = CONTAINER_SPECS.WAREHOUSE_PAGE_COUNT


func _ready() -> void:
	# why: 在 SaveManager 读档前完成所有常驻容器注册，保证存档回放容器就绪
	CONTAINER_SPECS.register_all()


static func page_name(page: int) -> String:
	return CONTAINER_IDS.warehouse_page(page)


func add_item(item_data: ItemData) -> bool:
	for page in PAGE_COUNT:
		if GBIS.add_item(page_name(page), item_data):
			return true
	return false


func add_item_to_page(page: int, item_data: ItemData) -> bool:
	if page < 0 or page >= PAGE_COUNT:
		return false
	return GBIS.add_item(page_name(page), item_data)


func add_item_instance(item_data: ItemData) -> bool:
	for page in PAGE_COUNT:
		if GBIS.add_item_instance(page_name(page), item_data):
			return true
	return false


func add_item_instance_to_page(page: int, item_data: ItemData) -> bool:
	if page < 0 or page >= PAGE_COUNT:
		return false
	return GBIS.add_item_instance(page_name(page), item_data)
