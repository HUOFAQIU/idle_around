class_name ContainerData
extends Resource

signal item_added(item_data: ItemData, grids: Array[Vector2i])
signal item_removed(item_data: ItemData)
signal item_updated(grid_id: Vector2i)
signal cleared

enum DropState {
	BLOCKED,
	PLACE,
	STACK,
	SWAP,
}

const DEFAULT_INVENTORY_NAME: String = "Inventory"

## 库存列数
@export_storage var columns: int = 2
## 库存行数
@export_storage var rows: int = 2
## 库存名称
@export_storage var container_name: String
## 允许存放的物品大类列表
@export_storage var avilable_types: Array[String]
## 魂器类型限制（空 = 不限制；COMBAT / TOOL）
@export_storage var vessel_kind: String = ""
## 最多容纳物品件数；0 = 不限制（角色魂器网格不设）
@export_storage var max_items: int = 0
## 是否为商店容器
@export_storage var is_shop: bool = false

## 当前存放的物品数据列表
@export_storage var items: Array[ItemData] = []
## 物品到占据网格的映射(Array[grid_id: Vector2i])
@export_storage var item_grids_map: Dictionary[ItemData, Array]
## 格子到物品的映射
@export_storage var grid_item_map: Dictionary[Vector2i, ItemData] = {}

var _owner_ref: WeakRef = null
var accept_rule: Callable = Callable()


static func anchor_of(grids: Array[Vector2i]) -> Vector2i:
	var anchor: Vector2i = grids[0]
	for grid in grids:
		anchor.x = mini(anchor.x, grid.x)
		anchor.y = mini(anchor.y, grid.y)
	return anchor


@warning_ignore("shadowed_variable")
func _init(
		container_name: String = DEFAULT_INVENTORY_NAME,
		columns: int = 0,
		rows: int = 0,
		avilable_types: Array[String] = []
) -> void:
	self.container_name = container_name
	self.avilable_types = avilable_types
	self.columns = columns
	self.rows = rows
	for row in rows:
		for col in columns:
			var pos := Vector2i(col, row)
			grid_item_map[pos] = null


func clear() -> void:
	items = []
	item_grids_map = {}
	for row in rows:
		for col in columns:
			var pos := Vector2i(col, row)
			grid_item_map[pos] = null
	cleared.emit()


func can_fit(item_data: ItemData) -> bool:
	if not can_accept(item_data):
		return false
	return not _find_first_availble_grids(item_data).is_empty()


func can_fit_with_stacks(item_data: ItemData) -> bool:
	if item_data == null or has_item(item_data):
		return false
	if item_data is StackableData:
		var incoming := item_data as StackableData
		var remaining := incoming.current_amount
		for existing in find_item_data_by_item_name(incoming.item_name):
			if not existing is StackableData or existing.is_full():
				continue
			if not can_accept(incoming, existing):
				continue
			var stack := existing as StackableData
			remaining -= stack.stack_size - stack.current_amount
			if remaining <= 0:
				return true
	return can_fit(item_data)


func add_item(item_data: ItemData) -> Array[Vector2i]:
	if not can_accept(item_data):
		return []
	var grids := _find_first_availble_grids(item_data)
	_add_item_to_grids(item_data, grids)
	return grids


func remove_item(item: ItemData) -> bool:
	if items.has(item):
		var grids := item_grids_map[item]
		for grid in grids:
			grid_item_map[grid] = null
		items.erase(item)
		item_grids_map.erase(item)
		item_removed.emit(item)
		return true
	return false


func can_accept(item_data: ItemData, replacing: ItemData = null) -> bool:
	if item_data == null or has_item(item_data):
		return false
	if _would_create_cycle(item_data):
		return false
	if not avilable_types.is_empty() and not avilable_types.has(item_data.category):
		return false
	if not _has_capacity_for(replacing):
		return false
	if vessel_kind != "" and item_data.container_kind_tag() != vessel_kind:
		return false
	return not accept_rule.is_valid() or bool(accept_rule.call(self, item_data))


func _would_create_cycle(item: ItemData) -> bool:
	var owner := get_owner_item()
	return owner != null and (item == owner or item.contains_item(owner))


func _has_capacity_for(replacing: ItemData) -> bool:
	var effective_count := items.size() - (1 if replacing != null and items.has(replacing) else 0)
	return max_items <= 0 or effective_count < max_items


func drop_state_at(
		item_data: ItemData,
		hovered_grid: Vector2i,
		grab_offset: Vector2i
) -> DropState:
	if item_data == null:
		return DropState.BLOCKED
	var scan := _scan_footprint(item_data, hovered_grid, grab_offset)
	if not bool(scan["valid"]):
		return DropState.BLOCKED
	var occupant := scan["occupant"] as ItemData
	if occupant == null:
		return DropState.PLACE if can_accept(item_data) else DropState.BLOCKED
	if not can_accept(item_data, occupant):
		return DropState.BLOCKED
	return _occupied_drop_state(item_data, occupant, scan)


func _occupied_drop_state(item_data: ItemData, occupant: ItemData, scan: Dictionary) -> DropState:
	var covered := int(scan["covered"])
	var occupied := int(scan["occupied"])
	if (
			occupied == covered
			and item_data is StackableData
			and occupant is StackableData
			and item_data.item_name == occupant.item_name
	):
		var occupant_grids: Array = item_grids_map.get(occupant, [])
		if not occupant.is_full() and occupant_grids.size() == covered:
			return DropState.STACK
	return DropState.SWAP


func find_swap_target(
		item_data: ItemData,
		hovered_grid: Vector2i,
		grab_offset: Vector2i
) -> ItemData:
	if drop_state_at(item_data, hovered_grid, grab_offset) != DropState.SWAP:
		return null
	var scan := _scan_footprint(item_data, hovered_grid, grab_offset)
	return scan["occupant"] as ItemData


func _scan_footprint(
		item_data: ItemData,
		hovered_grid: Vector2i,
		grab_offset: Vector2i
) -> Dictionary:
	var start := hovered_grid - grab_offset
	var shape := item_data.get_shape()
	var occupant: ItemData = null
	var covered: int = 0
	var occupied: int = 0
	for row in shape.y:
		for col in shape.x:
			var grid := Vector2i(start.x + col, start.y + row)
			if not grid_item_map.has(grid):
				return {"valid": false, "occupant": null, "covered": 0, "occupied": 0}
			covered += 1
			var cell_item: ItemData = grid_item_map[grid]
			if cell_item == null:
				continue
			occupied += 1
			if occupant == null:
				occupant = cell_item
			elif occupant != cell_item:
				return {"valid": false, "occupant": null, "covered": 0, "occupied": 0}
	return {"valid": true, "occupant": occupant, "covered": covered, "occupied": occupied}


func find_grids_by_item_data(item_data: ItemData) -> Array[Vector2i]:
	return item_grids_map.get(item_data, [] as Array[Vector2i])


func has_item(item: ItemData) -> bool:
	return items.has(item)


func find_item_data_by_grid(grid_id: Vector2i) -> ItemData:
	return grid_item_map.get(grid_id)


func try_add_to_grid(item_data: ItemData, grid_id: Vector2i) -> Array[Vector2i]:
	if drop_state_at(item_data, grid_id, Vector2i.ZERO) != DropState.PLACE:
		return []
	var grids := _try_get_empty_grids_by_shape(grid_id, item_data.get_shape())
	_add_item_to_grids(item_data, grids)
	return grids


func find_item_data_by_item_name(item_name: String) -> Array[ItemData]:
	var ret: Array[ItemData] = []
	for item in items:
		if item.item_name == item_name:
			ret.append(item)
	return ret


func notify_item_updated(grid_id: Vector2i) -> void:
	item_updated.emit(grid_id)


func _add_item_to_grids(item_data: ItemData, grids: Array[Vector2i]) -> bool:
	if not grids.is_empty():
		items.append(item_data)
		item_grids_map[item_data] = grids
		for grid in grids:
			grid_item_map[grid] = item_data
		item_added.emit(item_data, grids)
		return true
	return false


func _find_first_availble_grids(item: ItemData) -> Array[Vector2i]:
	var item_shape := item.get_shape()
	for row in rows:
		for col in columns:
			if grid_item_map[Vector2i(col, row)] == null:
				var grids := _try_get_empty_grids_by_shape(Vector2i(col, row), item_shape)
				if not grids.is_empty():
					return grids
	return []


func _try_get_empty_grids_by_shape(start: Vector2i, shape: Vector2i) -> Array[Vector2i]:
	var ret: Array[Vector2i] = []
	for row in shape.y:
		for col in shape.x:
			var grid_id := Vector2i(start.x + col, start.y + row)
			if grid_item_map.has(grid_id) and grid_item_map[grid_id] == null:
				ret.append(grid_id)
			else:
				return []
	return ret


func set_owner_item(item: ItemData) -> void:
	_owner_ref = weakref(item) if item != null else null


func get_owner_item() -> ItemData:
	if _owner_ref == null:
		return null
	return _owner_ref.get_ref() as ItemData
