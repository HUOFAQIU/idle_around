class_name DragOrigin
extends RefCounted

var container: ContainerData
var grid: Vector2i


func _init(source: ContainerData, anchor: Vector2i) -> void:
	container = source
	grid = anchor


func restore(inventory: InventoryService, item: ItemData) -> bool:
	return inventory.restore_to_container(container, grid, item)
