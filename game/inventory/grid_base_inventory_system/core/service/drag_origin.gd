class_name DragOrigin
extends RefCounted

enum Kind {
	NONE,
	GRID,
}

var kind: Kind = Kind.NONE
var container_name: String = ""
var container: ContainerData = null
var grid: Vector2i = Vector2i.ZERO


static func from_grid(
		source_container: String,
		source_grid: Vector2i,
		source_data: ContainerData = null
) -> DragOrigin:
	var origin := DragOrigin.new()
	origin.kind = Kind.GRID
	origin.container_name = source_container
	origin.container = source_data
	origin.grid = source_grid
	return origin


static func none() -> DragOrigin:
	return DragOrigin.new()
