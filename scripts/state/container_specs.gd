class_name ContainerSpecs
extends RefCounted

const ContainerIdsScript: GDScript = preload("res://game/inventory/model/container_ids.gd")

const WAREHOUSE_PAGE_COUNT: int = 10
const WAREHOUSE_COLUMNS: int = 18
const WAREHOUSE_ROWS: int = 24
const WAREHOUSE_TYPES: Array[String] = []

const VESSEL_GRID_COLUMNS: int = 9
const VESSEL_GRID_ROWS: int = 2
const VESSEL_GRID_TYPES: Array[String] = ["VESSEL"]
const VESSEL_GRID_KIND: String = "COMBAT"


static func register_all() -> void:
	for page in WAREHOUSE_PAGE_COUNT:
		Inventory.inventory_service.regist(
				ContainerIdsScript.warehouse_page(page),
				WAREHOUSE_COLUMNS,
				WAREHOUSE_ROWS,
				false,
				WAREHOUSE_TYPES.duplicate()
		)
	var vessel_grid := Inventory.inventory_service.regist(
			ContainerIdsScript.VESSEL_GRID,
			VESSEL_GRID_COLUMNS,
			VESSEL_GRID_ROWS,
			false,
			VESSEL_GRID_TYPES.duplicate()
	)
	if vessel_grid != null:
		vessel_grid.vessel_kind = VESSEL_GRID_KIND


static func persistent_container_names() -> Array[String]:
	var names: Array[String] = []
	for page in WAREHOUSE_PAGE_COUNT:
		names.append(ContainerIdsScript.warehouse_page(page))
	names.append(ContainerIdsScript.VESSEL_GRID)
	return names
