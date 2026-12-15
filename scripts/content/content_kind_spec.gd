class_name ContentKindSpec extends RefCounted

const ContentKindScript: GDScript = preload("res://scripts/content/content_kind.gd")


static func all() -> Array[Dictionary]:
	var specs := _battle_specs()
	specs.append_array(_world_specs())
	return specs


static func _battle_specs() -> Array[Dictionary]:
	return [
		{
			"kind": ContentKindScript.Kind.SOUL,
			"key": "souls",
			"label": "魂灵",
			"id_field": "id",
			"path_field": "path",
			"id_suffix": "_soul",
			"is_tag": false,
			"core_dir": "souls",
			"core_suffixes": ["_soul.gd"],
		},
		{
			"kind": ContentKindScript.Kind.MONSTER,
			"key": "monsters",
			"label": "怪物",
			"id_field": "id",
			"path_field": "path",
			"id_suffix": "_monster",
			"is_tag": false,
			"core_dir": "monsters",
			"core_suffixes": ["_monster.tres"],
		},
		{
			"kind": ContentKindScript.Kind.VESSEL,
			"key": "vessels",
			"label": "魂器",
			"id_field": "id",
			"path_field": "path",
			"id_suffix": "_vessel",
			"is_tag": false,
			"core_dir": "vessels",
			"core_suffixes": ["_vessel.tres"],
		},
		{
			"kind": ContentKindScript.Kind.WEATHER,
			"key": "weathers",
			"label": "天气",
			"id_field": "id",
			"path_field": "path",
			"id_suffix": "_weather",
			"is_tag": false,
			"core_dir": "weathers",
			"core_suffixes": ["_weather.gd", "_weather.tres"],
		},
		{
			"kind": ContentKindScript.Kind.CUE,
			"key": "cues",
			"label": "Cue",
			"id_field": "tag",
			"path_field": "scene",
			"id_suffix": "",
			"is_tag": true,
			"core_dir": "cues",
			"core_suffixes": [".tscn", ".tres"],
		},
	]


static func _world_specs() -> Array[Dictionary]:
	return [
		{
			"kind": ContentKindScript.Kind.MAP,
			"key": "maps",
			"label": "地图",
			"id_field": "id",
			"path_field": "path",
			"id_suffix": "_map",
			"is_tag": false,
			"core_dir": "maps",
			"core_suffixes": ["_map.tres"],
		},
		{
			"kind": ContentKindScript.Kind.ITEM,
			"key": "items",
			"label": "物品",
			"id_field": "id",
			"path_field": "path",
			"id_suffix": "",
			"is_tag": false,
			"core_dir": "items",
			"core_suffixes": [".tres"],
		},
		{
			"kind": ContentKindScript.Kind.STONE,
			"key": "stones",
			"label": "修饰石",
			"id_field": "id",
			"path_field": "path",
			"id_suffix": "_stone",
			"is_tag": false,
			"core_dir": "stones",
			"core_suffixes": ["_stone.tres"],
		},
	]


static func for_key(key: String) -> Dictionary:
	for spec in all():
		if String(spec.get("key", "")) == key:
			return spec
	return {}
