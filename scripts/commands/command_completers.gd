extends RefCounted

const InventoryApi: GDScript = preload("res://scripts/test_api/inventory.gd")
const Soul: GDScript = preload("res://scripts/test_api/soul.gd")
const Battle: GDScript = preload("res://scripts/test_api/battle.gd")
const Map: GDScript = preload("res://scripts/test_api/map.gd")
const CharacterCatalogScript: GDScript = preload(
		"res://game/content/characters/character_catalog.gd")
const MapBoardScript: GDScript = preload("res://scripts/state/map_board.gd")
const SaveStorageScript: GDScript = preload("res://scripts/save/save_storage.gd")


static func soul_ids() -> PackedStringArray:
	return _to_packed(Soul.get_soul_ids())


static func vessel_ids() -> PackedStringArray:
	return _to_packed(InventoryApi.get_vessel_ids())


static func container_names() -> PackedStringArray:
	return InventoryApi.get_container_names()


static func monster_ids() -> PackedStringArray:
	return _to_packed(Battle.get_monster_ids())


static func map_ids() -> PackedStringArray:
	return _to_packed(Map.get_map_ids())


static func weather_ids() -> PackedStringArray:
	return _to_packed(Battle.get_weather_ids())


static func character_ids() -> PackedStringArray:
	var result := PackedStringArray()
	for character in CharacterCatalogScript.all():
		if character != null:
			result.append(String(character.id))
	return result


static func map_slots() -> PackedStringArray:
	return _number_range(MapBoardScript.SLOT_COUNT)


static func save_slots() -> PackedStringArray:
	return _number_range(SaveStorageScript.SLOT_COUNT)


static func damage_targets() -> PackedStringArray:
	return PackedStringArray(["enemy", "player"])


static func _number_range(count: int) -> PackedStringArray:
	var result := PackedStringArray()
	for index in count:
		result.append(str(index))
	return result


static func _to_packed(values: Array) -> PackedStringArray:
	var result := PackedStringArray()
	for value in values:
		result.append(String(value))
	return result
