extends RefCounted
class_name BaseContainerService

var _container_repository: ContainerRepository = ContainerRepository.instance


func regist(
		container_name: String,
		columns: int,
		rows: int,
		is_shop: bool,
		avilable_types: Array[String] = []
) -> ContainerData:
	return _container_repository.add_container(container_name, columns, rows, avilable_types, is_shop)


func find_item_data_by_item_name(container_name: String, item_name: String) -> Array[ItemData]:
	var inv := _container_repository.get_container(container_name)
	if inv != null:
		return inv.find_item_data_by_item_name(item_name)
	return []


func find_item_data_by_grid(container_name: String, grid_id: Vector2i) -> ItemData:
	var inv := _container_repository.get_container(container_name)
	return inv.find_item_data_by_grid(grid_id) if inv != null else null


func place_to(container_name: String, item_data: ItemData, grid_id: Vector2i) -> bool:
	return place_to_container(_container_repository.get_container(container_name), item_data, grid_id)


func place_to_container(container: ContainerData, item_data: ItemData, grid_id: Vector2i) -> bool:
	if container == null or item_data == null:
		return false
	var grids := container.try_add_to_grid(
			item_data,
			grid_id - GBIS.moving_item_service.moving_item_offset
	)
	if not grids.is_empty():
		GBIS.sig_inv_item_added.emit(container.container_name, item_data, grids)
		return true
	return false
