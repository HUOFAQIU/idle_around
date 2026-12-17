class_name BaseContainerService
extends RefCounted

var _container_repository: ContainerRepository = ContainerRepository.instance


func regist(
		container_name: String,
		columns: int,
		rows: int,
		is_shop: bool,
		avilable_types: Array[String] = []
) -> ContainerData:
	return _container_repository.add_container(container_name, columns, rows, avilable_types, is_shop)
