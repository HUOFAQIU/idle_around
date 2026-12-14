extends Node

const ContentKindScript: GDScript = preload("res://scripts/mod/content_kind.gd")
const GAME_VERSION_SETTING: String = "application/config/version"
const ModPathsScript: GDScript = preload("res://scripts/mod/mod_paths.gd")
const ModValidator: GDScript = preload("res://scripts/mod/mod_content_validator.gd")
const ModDiscoveryScript = preload("res://scripts/mod/mod_discovery.gd")
const ModRegistry = preload("res://scripts/mod/mod_content_registry.gd")
const StartupTimingScript: GDScript = preload("res://scripts/debug/startup_timing.gd")

var _mods: Array[ModInfo] = []
var _sorted_enabled: Array[ModInfo] = []
var _order: Array[StringName] = []
var _order_index: Dictionary[StringName, int] = {}
var _load_index: Dictionary[StringName, int] = {}
var _mods_by_id: Dictionary[StringName, ModInfo] = {}
var _errors: Array[String] = []
var _warnings: Array[String] = []
var _validator: ModContentValidator
var _discovery: ModDiscoveryScript
var _registry: ModRegistry
var _config := ConfigFile.new()
var _game_version: String = ""


func _init() -> void:
	StartupTimingScript.mark("首个 autoload")
	_game_version = String(ProjectSettings.get_setting(GAME_VERSION_SETTING, "0.0.0"))
	_validator = ModValidator.new(_mod_error, _content_root)
	_registry = ModRegistry.new(
			_validator, _mod_error,
			func() -> int: return _errors.size(),
			report_warning
	)
	_discovery = ModDiscoveryScript.new(
			_game_version,
			_is_enabled,
			_record_error,
			_mod_error,
		func(message: String) -> void: _warnings.append(message)
	)
	_load_config()
	_load_order()
	_discovery.discover(_mods, _mods_by_id, _order_index)
	_discovery.resolve_dependencies(_mods, _mods_by_id)
	_sorted_enabled = _discovery.sort_enabled(_mods, _mods_by_id)
	_load_index.clear()
	for index in _sorted_enabled.size():
		_load_index[_sorted_enabled[index].id] = index
	_mount_all()
	_registry.load_all(_sorted_enabled)
	for message in _errors:
		push_warning("ModLoader: " + message)
	for message in _warnings:
		push_warning("ModLoader: " + message)
	StartupTimingScript.mark("mod 加载完成")


func get_mods() -> Array[ModInfo]:
	var result: Array[ModInfo] = []
	result.assign(_mods)
	return result


func get_mod(mod_id: StringName) -> ModInfo:
	return _mods_by_id.get(mod_id)


func get_entries(kind: int) -> Array[ModContentEntry]:
	return _registry.entries_of(kind)


func get_soul_entries() -> Array[ModContentEntry]:
	return _registry.entries_of(ContentKindScript.Kind.SOUL)


func get_monster_entries() -> Array[ModContentEntry]:
	return _registry.entries_of(ContentKindScript.Kind.MONSTER)


func get_vessel_entries() -> Array[ModContentEntry]:
	return _registry.entries_of(ContentKindScript.Kind.VESSEL)


func get_weather_entries() -> Array[ModContentEntry]:
	return _registry.entries_of(ContentKindScript.Kind.WEATHER)


func get_cue_entries() -> Array[ModContentEntry]:
	return _registry.entries_of(ContentKindScript.Kind.CUE)


func get_map_entries() -> Array[ModContentEntry]:
	return _registry.entries_of(ContentKindScript.Kind.MAP)


func get_item_entries() -> Array[ModContentEntry]:
	return _registry.entries_of(ContentKindScript.Kind.ITEM)


func get_stone_entries() -> Array[ModContentEntry]:
	return _registry.entries_of(ContentKindScript.Kind.STONE)


func get_soul(id: StringName) -> SoulData:
	return _registry.get_by_id(ContentKindScript.Kind.SOUL, id) as SoulData


func get_soul_ids() -> Array[StringName]:
	return _registry.ids_of(ContentKindScript.Kind.SOUL)


func get_monster(id: StringName) -> MonsterData:
	return _registry.get_by_id(ContentKindScript.Kind.MONSTER, id) as MonsterData


func get_monster_ids() -> Array[StringName]:
	return _registry.ids_of(ContentKindScript.Kind.MONSTER)


func get_vessel(id: StringName) -> SoulVesselData:
	return _registry.get_by_id(ContentKindScript.Kind.VESSEL, id) as SoulVesselData


func get_vessel_ids() -> Array[StringName]:
	return _registry.ids_of(ContentKindScript.Kind.VESSEL)


func get_weather(id: StringName) -> WeatherDef:
	return _registry.get_by_id(ContentKindScript.Kind.WEATHER, id) as WeatherDef


func get_weather_ids() -> Array[StringName]:
	return _registry.ids_of(ContentKindScript.Kind.WEATHER)


func get_map(id: StringName) -> MapData:
	return _registry.get_by_id(ContentKindScript.Kind.MAP, id) as MapData


func get_map_ids() -> Array[StringName]:
	return _registry.ids_of(ContentKindScript.Kind.MAP)


func get_item(id: StringName) -> ItemData:
	return _registry.get_by_id(ContentKindScript.Kind.ITEM, id) as ItemData


func get_item_ids() -> Array[StringName]:
	return _registry.ids_of(ContentKindScript.Kind.ITEM)


func get_stone(id: StringName) -> MapStoneData:
	return _registry.get_by_id(ContentKindScript.Kind.STONE, id) as MapStoneData


func get_stone_ids() -> Array[StringName]:
	return _registry.ids_of(ContentKindScript.Kind.STONE)


func get_any_item(id: StringName) -> ItemData:
	if id.is_empty():
		return null
	for kind in [
			ContentKindScript.Kind.ITEM,
			ContentKindScript.Kind.SOUL,
			ContentKindScript.Kind.VESSEL,
	]:
		var res := _registry.get_by_id(kind, id) as ItemData
		if res != null:
			return res
	return null


func has_cue(tag: StringName) -> bool:
	return _registry.has_id(ContentKindScript.Kind.CUE, tag)


func get_errors() -> Array[String]:
	return _errors.duplicate()


func get_warnings() -> Array[String]:
	return _warnings.duplicate()


func get_load_order() -> Array[StringName]:
	var result: Array[StringName] = []
	for mod in _sorted_enabled:
		result.append(mod.id)
	return result


func get_user_order() -> Array[StringName]:
	var result: Array[StringName] = []
	for mod in _mods:
		if mod.is_builtin():
			result.append(mod.id)
	for mod_id in _order:
		if _mods_by_id.has(mod_id) and not result.has(mod_id):
			result.append(mod_id)
	for mod in _mods:
		if not result.has(mod.id):
			result.append(mod.id)
	return result


func set_mod_order(ids: Array[StringName]) -> bool:
	var normalized: Array[StringName] = []
	for mod in _mods:
		if mod.is_builtin():
			normalized.append(mod.id)
	for mod_id in ids:
		if _mods_by_id.has(mod_id) and not normalized.has(mod_id):
			normalized.append(mod_id)
	for mod in _mods:
		if not normalized.has(mod.id):
			normalized.append(mod.id)
	_order = normalized
	_rebuild_order_index()
	var packed := PackedStringArray()
	for mod_id in _order:
		packed.append(String(mod_id))
	_config.set_value("order", "list", packed)
	var err := _config.save(ModPathsScript.CONFIG_PATH)
	if err != OK:
		push_warning("ModLoader: 写入 %s 失败（%d）" % [ModPathsScript.CONFIG_PATH, err])
		return false
	push_warning("ModLoader: 加载顺序已保存，重启后生效")
	return true


func report_warning(message: String) -> void:
	_warnings.append(message)
	push_warning("ModLoader: " + message)


func get_mod_list() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mod in _mods:
		result.append({
			"id": String(mod.id),
			"name": mod.name,
			"version": mod.version,
			"author": mod.author,
			"description": mod.description,
			"enabled": mod.enabled,
			"blocked": mod.blocked,
			"loaded": mod.loaded,
			"mounted": mod.mounted,
			"load_index": _load_index.get(mod.id, -1),
			"source": _source_name(mod.source),
			"builtin": mod.is_builtin(),
			"locked": mod.is_builtin(),
			"souls": mod.get_count(ContentKindScript.Kind.SOUL),
			"monsters": mod.get_count(ContentKindScript.Kind.MONSTER),
			"vessels": mod.get_count(ContentKindScript.Kind.VESSEL),
			"weathers": mod.get_count(ContentKindScript.Kind.WEATHER),
			"cues": mod.get_count(ContentKindScript.Kind.CUE),
			"maps": mod.get_count(ContentKindScript.Kind.MAP),
			"items": mod.get_count(ContentKindScript.Kind.ITEM),
			"stones": mod.get_count(ContentKindScript.Kind.STONE),
			"errors": mod.errors.duplicate(),
			"warnings": mod.warnings.duplicate(),
		})
	return result


func is_mod_enabled(mod_id: StringName) -> bool:
	var mod: ModInfo = _mods_by_id.get(mod_id)
	return mod != null and mod.enabled


func set_mod_enabled(mod_id: StringName, enabled: bool) -> bool:
	var mod: ModInfo = _mods_by_id.get(mod_id)
	if mod == null:
		push_warning("ModLoader: 未知 mod %s" % mod_id)
		return false
	if mod.is_builtin():
		push_warning("ModLoader: 内置 mod %s 不能禁用" % mod_id)
		return false
	mod.enabled = enabled
	_config.set_value("mods", String(mod_id), enabled)
	var err := _config.save(ModPathsScript.CONFIG_PATH)
	if err != OK:
		push_warning("ModLoader: 写入 %s 失败（%d）" % [ModPathsScript.CONFIG_PATH, err])
		return false
	push_warning("ModLoader: mod %s 的启用状态已保存，重启后生效" % mod_id)
	return true


func _source_name(source: ModInfo.Source) -> String:
	match source:
		ModInfo.Source.BUILTIN:
			return "builtin"
		ModInfo.Source.WORKSHOP:
			return "workshop"
		_:
			return "local"


func _load_config() -> void:
	var err := _config.load(ModPathsScript.CONFIG_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		_record_error("读取 %s 失败（%d）" % [ModPathsScript.CONFIG_PATH, err])


func _load_order() -> void:
	var raw: Variant = _config.get_value("order", "list", PackedStringArray())
	if not raw is PackedStringArray and not raw is Array:
		return
	for value in raw:
		var mod_id := StringName(String(value))
		if not mod_id.is_empty() and not _order.has(mod_id):
			_order.append(mod_id)
	_rebuild_order_index()


func _rebuild_order_index() -> void:
	_order_index.clear()
	for index in _order.size():
		_order_index[_order[index]] = index


func _is_enabled(mod_id: StringName) -> bool:
	return bool(_config.get_value("mods", String(mod_id), true))


func _mount_all() -> void:
	for mod in _sorted_enabled:
		if not _validator.validate_override_paths(mod):
			mod.blocked = true
			continue
		if mod.pack_path.is_empty():
			mod.loaded = true
			continue
		if not FileAccess.file_exists(mod.pack_path):
			_mod_error(mod, "找不到 %s" % mod.pack_path)
			continue
		var absolute_path := ProjectSettings.globalize_path(mod.pack_path)
		if not ProjectSettings.load_resource_pack(absolute_path, true):
			_mod_error(mod, "PCK 挂载失败：%s" % mod.pack_path)
			continue
		mod.mounted = true
		mod.loaded = true


func _content_root(mod: ModInfo) -> String:
	return _registry.content_root(mod)


func _record_error(message: String) -> void:
	_errors.append(message)


func _mod_error(mod: ModInfo, message: String) -> void:
	var text := "%s: %s" % [mod.id, message]
	mod.errors.append(text)
	_errors.append(text)
