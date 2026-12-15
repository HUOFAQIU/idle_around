extends Node

const ContentKindScript: GDScript = preload("res://scripts/content/content_kind.gd")
const ContentKindSpecScript: GDScript = preload("res://scripts/content/content_kind_spec.gd")
const StartupTimingScript = preload("res://scripts/debug/startup_timing.gd")

var _entries_by_kind: Dictionary[int, Array] = {}
var _items_by_kind: Dictionary[int, Dictionary] = {}


func _init() -> void:
	StartupTimingScript.mark("首个 autoload")
	for spec in ContentKindSpecScript.all():
		var kind := int(spec.get("kind", ContentKindScript.Kind.SOUL))
		var entries: Array[ContentEntry] = []
		_entries_by_kind[kind] = entries
		_items_by_kind[kind] = {}


func register(entry: ContentEntry) -> bool:
	if has_id(entry.kind, entry.content_id):
		return false
	_items_by_kind[entry.kind][entry.content_id] = entry.resource
	(_entries_by_kind[entry.kind] as Array).append(entry)
	return true


func get_entries(kind: int) -> Array[ContentEntry]:
	var result: Array[ContentEntry] = []
	var stored: Variant = _entries_by_kind.get(kind, [])
	if stored is Array:
		result.assign(stored)
	return result


func _by_id_map(kind: int) -> Dictionary:
	return _items_by_kind.get(kind, {})


func get_by_id(kind: int, id: StringName) -> Resource:
	return _by_id_map(kind).get(id, null) as Resource


func ids_of(kind: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_by_id_map(kind).keys())
	return ids


func has_id(kind: int, id: StringName) -> bool:
	return _by_id_map(kind).has(id)


func get_soul_entries() -> Array[ContentEntry]:
	return get_entries(ContentKindScript.Kind.SOUL)


func get_monster_entries() -> Array[ContentEntry]:
	return get_entries(ContentKindScript.Kind.MONSTER)


func get_vessel_entries() -> Array[ContentEntry]:
	return get_entries(ContentKindScript.Kind.VESSEL)


func get_weather_entries() -> Array[ContentEntry]:
	return get_entries(ContentKindScript.Kind.WEATHER)


func get_cue_entries() -> Array[ContentEntry]:
	return get_entries(ContentKindScript.Kind.CUE)


func get_map_entries() -> Array[ContentEntry]:
	return get_entries(ContentKindScript.Kind.MAP)


func get_item_entries() -> Array[ContentEntry]:
	return get_entries(ContentKindScript.Kind.ITEM)


func get_stone_entries() -> Array[ContentEntry]:
	return get_entries(ContentKindScript.Kind.STONE)


func get_soul(id: StringName) -> SoulData:
	return get_by_id(ContentKindScript.Kind.SOUL, id) as SoulData


func get_soul_ids() -> Array[StringName]:
	return ids_of(ContentKindScript.Kind.SOUL)


func get_monster(id: StringName) -> MonsterData:
	return get_by_id(ContentKindScript.Kind.MONSTER, id) as MonsterData


func get_monster_ids() -> Array[StringName]:
	return ids_of(ContentKindScript.Kind.MONSTER)


func get_vessel(id: StringName) -> SoulVesselData:
	return get_by_id(ContentKindScript.Kind.VESSEL, id) as SoulVesselData


func get_vessel_ids() -> Array[StringName]:
	return ids_of(ContentKindScript.Kind.VESSEL)


func get_weather(id: StringName) -> WeatherDef:
	return get_by_id(ContentKindScript.Kind.WEATHER, id) as WeatherDef


func get_weather_ids() -> Array[StringName]:
	return ids_of(ContentKindScript.Kind.WEATHER)


func get_map(id: StringName) -> MapData:
	return get_by_id(ContentKindScript.Kind.MAP, id) as MapData


func get_map_ids() -> Array[StringName]:
	return ids_of(ContentKindScript.Kind.MAP)


func get_item(id: StringName) -> ItemData:
	return get_by_id(ContentKindScript.Kind.ITEM, id) as ItemData


func get_item_ids() -> Array[StringName]:
	return ids_of(ContentKindScript.Kind.ITEM)


func get_stone(id: StringName) -> MapStoneData:
	return get_by_id(ContentKindScript.Kind.STONE, id) as MapStoneData


func get_stone_ids() -> Array[StringName]:
	return ids_of(ContentKindScript.Kind.STONE)


func get_any_item(id: StringName) -> ItemData:
	if id.is_empty():
		return null
	for kind in [
			ContentKindScript.Kind.ITEM,
			ContentKindScript.Kind.SOUL,
			ContentKindScript.Kind.VESSEL,
	]:
		var res := get_by_id(kind, id) as ItemData
		if res != null:
			return res
	return null


func has_cue(tag: StringName) -> bool:
	return has_id(ContentKindScript.Kind.CUE, tag)
