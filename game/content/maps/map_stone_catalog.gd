class_name MapStoneCatalog
extends RefCounted


static func get_all() -> Array[MapStoneData]:
	var result: Array[MapStoneData] = []
	for entry in ContentDB.get_stone_entries():
		var stone := entry.resource as MapStoneData
		if stone != null:
			result.append(stone)
	return result


static func get_stone(id: StringName) -> MapStoneData:
	return ContentDB.get_stone(id)


static func get_ids() -> Array[StringName]:
	return ContentDB.get_stone_ids()
