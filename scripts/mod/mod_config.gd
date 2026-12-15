class_name ModConfig extends RefCounted

var _file := ConfigFile.new()
var _order: Array[StringName] = []


static func _id_before(a: StringName, b: StringName) -> bool:
	return String(a) < String(b)


static func ordered_ids(mods: Array[ModInfo], preferred: Array[StringName]) -> Array[StringName]:
	var result: Array[StringName] = []
	var remaining: Dictionary[StringName, bool] = {}
	for mod in mods:
		if mod.is_builtin():
			result.append(mod.id)
		else:
			remaining[mod.id] = true
	result.sort_custom(_id_before)
	if result.has(&"core"):
		result.erase(&"core")
		result.push_front(&"core")
	for id in preferred:
		if remaining.erase(id):
			result.append(id)
	var extra := remaining.keys()
	extra.sort_custom(_id_before)
	result.append_array(extra)
	return result


func load_config() -> Error:
	var err := _file.load(ModPaths.CONFIG_PATH)
	if err != OK:
		return err
	var raw: Variant = _file.get_value("order", "list", PackedStringArray())
	if raw is PackedStringArray or raw is Array:
		for value in raw:
			_order.append(StringName(String(value)))
	return OK


func get_order(mods: Array[ModInfo]) -> Array[StringName]:
	return ordered_ids(mods, _order)


func set_order(mods: Array[ModInfo], ids: Array[StringName]) -> bool:
	var normalized := ordered_ids(mods, ids)
	if not _save_value("order", "list", PackedStringArray(normalized)):
		return false
	_order = normalized
	return true


func is_enabled(id: StringName) -> bool:
	return bool(_file.get_value("mods", String(id), true))


func set_enabled(id: StringName, enabled: bool) -> bool:
	return _save_value("mods", String(id), enabled)


func _save_value(section: String, key: String, value: Variant) -> bool:
	var had_key := _file.has_section_key(section, key)
	var previous: Variant = _file.get_value(section, key, null) if had_key else null
	_file.set_value(section, key, value)
	var err := _file.save(ModPaths.CONFIG_PATH)
	if err == OK:
		return true
	if had_key:
		_file.set_value(section, key, previous)
	else:
		_file.erase_section_key(section, key)
	push_warning("ModConfig: 写入 %s 失败（%d）" % [ModPaths.CONFIG_PATH, err])
	return false
