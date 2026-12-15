extends Node

const ContentKindScript: GDScript = preload("res://scripts/content/content_kind.gd")
const GAME_VERSION_SETTING: String = "application/config/version"
const ModPathsScript: GDScript = preload("res://scripts/mod/mod_paths.gd")
const StartupTimingScript: GDScript = preload("res://scripts/debug/startup_timing.gd")

var _mods: Array[ModInfo] = []
var _loaded_mods: Array[ModInfo] = []
var _load_index: Dictionary[StringName, int] = {}
var _mods_by_id: Dictionary[StringName, ModInfo] = {}
var _errors: Array[String] = []
var _warnings: Array[String] = []
var _config := ModConfig.new()


static func mount_candidates(
		candidates: Array[ModInfo],
		validate_overrides_fn: Callable,
		mount_pack_fn: Callable
) -> Array[ModInfo]:
	var loaded_mods: Array[ModInfo] = []
	for mod in candidates:
		if mod.load_state != ModInfo.LoadState.PENDING:
			continue
		if not bool(validate_overrides_fn.call(mod)):
			mod.load_state = ModInfo.LoadState.BLOCKED
			continue
		if mod.pack_path.is_empty():
			mod.load_state = ModInfo.LoadState.LOADED_LOOSE
			loaded_mods.append(mod)
			continue
		if not bool(mount_pack_fn.call(mod)):
			mod.load_state = ModInfo.LoadState.MOUNT_FAILED
			continue
		mod.load_state = ModInfo.LoadState.LOADED_PACK
		loaded_mods.append(mod)
	return loaded_mods


func _init() -> void:
	var game_version := String(ProjectSettings.get_setting(GAME_VERSION_SETTING, "0.0.0"))
	var validator := ModContentValidator.new(_mod_error)
	var err := _config.load_config()
	if err != OK and err != ERR_FILE_NOT_FOUND:
		_record_error("读取 %s 失败（%d）" % [ModPathsScript.CONFIG_PATH, err])
	var discovery := ModDiscovery.new(
			game_version,
			_config.is_enabled,
			_record_error,
			func(message: String) -> void: _warnings.append(message)
	)
	discovery.discover(_mods, _mods_by_id)
	var ordered: Array[ModInfo] = []
	for id in get_user_order():
		ordered.append(_mods_by_id[id])
	_mods = ordered
	_loaded_mods = mount_candidates(_mods, validator.validate_override_paths, _mount_pack)
	_rebuild_load_index()
	var content_loader := ModContentLoader.new(validator, _mod_error, report_warning)
	content_loader.load_all(_loaded_mods)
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


func get_errors() -> Array[String]:
	return _errors.duplicate()


func get_warnings() -> Array[String]:
	return _warnings.duplicate()


func get_load_order() -> Array[StringName]:
	var result: Array[StringName] = []
	for mod in _loaded_mods:
		result.append(mod.id)
	return result


func get_user_order() -> Array[StringName]:
	return _config.get_order(_mods)


func set_mod_order(ids: Array[StringName]) -> bool:
	return _config.set_order(_mods, ids)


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
			"enabled": mod.configured_enabled,
			"load_state": mod.load_state,
			"pending_enabled": mod.has_pending_enabled_change(),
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
	return mod != null and mod.configured_enabled


func set_mod_enabled(mod_id: StringName, enabled: bool) -> bool:
	var mod: ModInfo = _mods_by_id.get(mod_id)
	if mod == null:
		push_warning("ModLoader: 未知 mod %s" % mod_id)
		return false
	if mod.is_builtin():
		push_warning("ModLoader: 内置 mod %s 不能禁用" % mod_id)
		return false
	if not _config.set_enabled(mod_id, enabled):
		return false
	mod.configured_enabled = enabled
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


func _mount_pack(mod: ModInfo) -> bool:
	if not FileAccess.file_exists(mod.pack_path):
		_mod_error(mod, "找不到 %s" % mod.pack_path)
		return false
	var absolute_path := ProjectSettings.globalize_path(mod.pack_path)
	if not ProjectSettings.load_resource_pack(absolute_path, true):
		_mod_error(mod, "PCK 挂载失败：%s" % mod.pack_path)
		return false
	return true


func _rebuild_load_index() -> void:
	_load_index.clear()
	for index in _loaded_mods.size():
		_load_index[_loaded_mods[index].id] = index


func _record_error(message: String) -> void:
	_errors.append(message)


func _mod_error(mod: ModInfo, message: String) -> void:
	var text := "%s: %s" % [mod.id, message]
	mod.errors.append(text)
	_errors.append(text)
