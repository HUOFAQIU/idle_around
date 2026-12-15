class_name MapCatalog
extends RefCounted

const FOREST_MAP_ID: StringName = &"forest_map"


static func get_map(id: StringName) -> MapData:
	return ContentDB.get_map(id)


static func get_map_ids() -> Array[StringName]:
	return ContentDB.get_map_ids()


static func make_map_item(id: StringName, p_rarity: int = 0) -> MapItemData:
	var map_data := get_map(id)
	if map_data == null:
		return null
	var item := MapItemData.new()
	item.map_data = map_data
	item.content_id = map_data.content_id
	item.item_name = "地图：%s" % map_data.display_name
	item.icon = map_data.icon
	item.columns = 2
	item.rows = 2
	item.category = "MAP"
	item.rarity = clampi(p_rarity, 1, 5) if p_rarity >= 1 else 0
	return item


static func collect_problems() -> Array[String]:
	var problems: Array[String] = []
	for id in get_map_ids():
		var map_data := get_map(id)
		if map_data == null:
			problems.append("地图资源打不开：%s" % id)
			continue
		problems.append_array(map_data.collect_problems())
		_check_pool_monsters(problems, id, map_data.mob_pool, "小怪池")
		_check_pool_monsters(problems, id, map_data.elite_pool, "精英池")
		if map_data.boss_entry != null and not map_data.boss_entry.monster_id.is_empty():
			if ContentDB.get_monster(map_data.boss_entry.monster_id) == null:
				problems.append("%s：首领怪物不存在 %s" % [id, map_data.boss_entry.monster_id])
		_check_map_weather(problems, id, map_data)
	return problems


static func _check_map_weather(problems: Array[String], id: StringName, map_data: MapData) -> void:
	if map_data.weather_id != &"" and ContentDB.get_weather(map_data.weather_id) == null:
		problems.append("%s：地图天气不存在 %s" % [id, map_data.weather_id])
	if map_data.stage_preset != null and map_data.stage_preset.default_weather_id != &"":
		if ContentDB.get_weather(map_data.stage_preset.default_weather_id) == null:
			problems.append("%s：舞台默认天气不存在 %s" % [id, map_data.stage_preset.default_weather_id])


static func _check_pool_monsters(
		problems: Array[String],
		map_id: StringName,
		pool: Array[MapSpawnPoolEntry],
		label: String
) -> void:
	for entry in pool:
		if entry == null or entry.monster_id.is_empty():
			continue
		if ContentDB.get_monster(entry.monster_id) == null:
			problems.append("%s：%s怪物不存在 %s" % [map_id, label, entry.monster_id])
