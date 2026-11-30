class_name MapStoneCatalog
extends RefCounted

static var _cache: Dictionary = {}
static var _ordered: Array[MapStoneData] = []
static var _stone_paths: Array[String] = []
static var _loaded: bool = false


static func register_paths(paths: Array[String]) -> void:
	_stone_paths = paths.duplicate()
	_loaded = false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_cache.clear()
	_ordered.clear()
	for path in _stone_paths:
		if not ResourceLoader.exists(path):
			continue
		var stone := load(path) as MapStoneData
		if stone == null or stone.content_id.is_empty():
			continue
		_cache[stone.content_id] = stone
		_ordered.append(stone)


static func get_all() -> Array[MapStoneData]:
	_ensure_loaded()
	return _ordered.duplicate()


static func get_stone(id: StringName) -> MapStoneData:
	_ensure_loaded()
	return _cache.get(id, null) as MapStoneData


static func get_ids() -> Array[StringName]:
	_ensure_loaded()
	var ids: Array[StringName] = []
	for stone in _ordered:
		ids.append(stone.content_id)
	return ids
