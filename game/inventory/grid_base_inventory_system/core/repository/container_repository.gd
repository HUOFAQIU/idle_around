class_name ContainerRepository
extends Resource

static var instance: ContainerRepository:
	get:
		if not instance:
			instance = ContainerRepository.new()
		return instance

## 所有背包数据
@export_storage var _container_data_map: Dictionary[String, ContainerData]
## 所有背包的快速移动关系
@export_storage var _quick_move_relations_map: Dictionary[String, Array]


func add_container(
		inv_name: String,
		columns: int,
		rows: int,
		avilable_types: Array[String],
		is_shop: bool = false
) -> ContainerData:
	var inv := get_container(inv_name)
	if not inv:
		var new_container := ContainerData.new(inv_name, columns, rows, avilable_types)
		new_container.is_shop = is_shop
		_container_data_map[inv_name] = new_container
		return new_container
	return inv


func get_container(inv_name: String) -> ContainerData:
	return _container_data_map.get(inv_name)


func has_container(container_name: String) -> bool:
	return _container_data_map.has(container_name)


func has_inventory(container_name: String) -> bool:
	var container := get_container(container_name)
	return container != null and not container.is_shop


func has_shop(container_name: String) -> bool:
	var container := get_container(container_name)
	return container != null and container.is_shop


func get_inventories() -> Array[ContainerData]:
	var inventories: Array[ContainerData] = []
	for container: ContainerData in _container_data_map.values():
		if container != null and not container.is_shop:
			inventories.append(container)
	return inventories


func get_shop_names() -> Array[String]:
	var names: Array[String] = []
	for key in _container_data_map:
		var container := _container_data_map[key]
		if container != null and container.is_shop:
			names.append(key)
	return names


func get_all_names() -> PackedStringArray:
	var names := PackedStringArray()
	for key in _container_data_map:
		names.append(key)
	names.sort()
	return names


func register_container_data(
		container_name: String,
		container: ContainerData,
		is_shop: bool = false
) -> void:
	if container == null:
		return
	container.container_name = container_name
	container.is_shop = is_shop
	_container_data_map[container_name] = container


func remove_container(container_name: String) -> void:
	_container_data_map.erase(container_name)


func add_quick_move_relation(inv_name: String, target_inv_name: String) -> void:
	if _quick_move_relations_map.has(inv_name):
		var relations := _quick_move_relations_map[inv_name]
		relations.append(target_inv_name)
	else:
		var arr: Array[String] = [target_inv_name]
		_quick_move_relations_map[inv_name] = arr


func remove_quick_move_relation(inv_name: String, target_inv_name: String) -> void:
	if _quick_move_relations_map.has(inv_name):
		var relations := _quick_move_relations_map[inv_name]
		relations.erase(target_inv_name)


func get_quick_move_targets(source: ContainerData) -> Array[ContainerData]:
	var targets: Array[ContainerData] = []
	if get_container(source.container_name) != source:
		return targets
	for target_name: String in _quick_move_relations_map.get(source.container_name, []):
		var target := get_container(target_name)
		if target != null and target != source:
			targets.append(target)
	return targets
