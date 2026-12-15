class_name ModContentValidator
extends RefCounted

const ContentNamingScript: GDScript = preload("res://scripts/content/content_naming.gd")
const ModPathsScript: GDScript = preload("res://scripts/mod/mod_paths.gd")

var _report_error: Callable
var _overrides: Dictionary = {}


static func can_reference(mod: ModInfo, id: StringName) -> bool:
	var text := String(id)
	return not text.contains(":") or text.begins_with(String(mod.id) + ":")


func _init(report_error: Callable) -> void:
	_report_error = report_error


func validate_references(mod: ModInfo, resource: Resource) -> bool:
	var refs: Array[StringName] = []
	if resource is MapData:
		_collect_map_ids(resource as MapData, refs)
	elif resource is MonsterData:
		var monster := resource as MonsterData
		for entry in monster.soul_entries:
			if entry != null:
				refs.append(entry.soul_id)
		_collect_loot_ids(monster.extra_loot, refs)
	elif resource is MapStoneData:
		refs.append((resource as MapStoneData).override_weather_id)
	for id in refs:
		if not can_reference(mod, id):
			_report_error.call(mod, "内容只能引用 Core 或本包：%s" % id)
			return false
	return true


func _collect_map_ids(data: MapData, refs: Array[StringName]) -> void:
	refs.append(data.weather_id)
	if data.stage_preset != null:
		refs.append(data.stage_preset.default_weather_id)
	for entry in data.mob_pool + data.elite_pool + [data.boss_entry]:
		if entry != null:
			refs.append(entry.monster_id)
	for table in [data.mob_loot, data.elite_loot, data.boss_loot]:
		_collect_loot_ids(table, refs)


func _collect_loot_ids(table: LootTable, refs: Array[StringName]) -> void:
	if table == null:
		return
	for pool in table.pools:
		if pool == null:
			continue
		for entry in pool.entries:
			if entry != null:
				refs.append(entry.item_id)
				if entry.item != null:
					refs.append(entry.item.content_id)


func validate_content_id(mod: ModInfo, spec: Dictionary, raw_id: String) -> bool:
	var global_namespace := mod.manifest.content_namespace == "global"
	if bool(spec.get("is_tag", false)):
		return _validate_cue_tag(mod, raw_id, global_namespace)

	if not global_namespace and not raw_id.begins_with(String(mod.id) + ":"):
		_report_error.call(mod, "内容 ID 必须以 %s: 开头：%s" % [mod.id, raw_id])
		return false
	var local_id: String = ContentNamingScript.local_id_of(StringName(raw_id), mod.id)
	if not ContentNamingScript.is_valid_local_id(local_id):
		_report_error.call(mod, "内容 ID 不合法（小写 snake_case）：%s" % raw_id)
		return false
	var suffix := String(spec.get("id_suffix", ""))
	if suffix.is_empty():
		return true
	if not local_id.ends_with(suffix) or local_id.length() <= suffix.length():
		_report_error.call(mod, "%s ID 应以 %s 结尾：%s" % [String(spec.get("label", "内容")), suffix, raw_id])
		return false
	return true


func _validate_cue_tag(mod: ModInfo, raw_id: String, global_namespace: bool) -> bool:
	var cue_prefix := _cue_tag_prefix(mod)
	if (
			not global_namespace
			and (not raw_id.begins_with(cue_prefix) or raw_id.length() == cue_prefix.length())
	):
		_report_error.call(mod, "cue 标签必须使用 %s 前缀：%s" % [cue_prefix, raw_id])
		return false
	if not ContentNamingScript.is_valid_tag(raw_id):
		_report_error.call(mod, "cue 标签不是合法 GAS 标签：%s" % raw_id)
		return false
	return true


func validate_override_paths(mod: ModInfo) -> bool:
	var valid := true
	for raw_path in mod.manifest.overrides:
		var path := raw_path.simplify_path()
		if not path.begins_with("res://"):
			_report_error.call(mod, "override 必须是 res:// 路径：%s" % raw_path)
			valid = false
			continue
		if _is_protected_override(mod, path):
			_report_error.call(mod, "不允许覆盖受保护路径：%s" % path)
			valid = false
	return valid


func validate_overrides(mod: ModInfo) -> void:
	for raw_path in mod.manifest.overrides:
		var path := raw_path.simplify_path()
		if not path.begins_with("res://") or _is_protected_override(mod, path):
			continue
		if not ResourceLoader.exists(path):
			_report_error.call(mod, "override 目标不存在：%s" % path)
			continue
		if _overrides.has(path) and _overrides[path] != mod.id:
			_report_error.call(mod, "override 路径已被 %s 覆盖：%s" % [_overrides[path], path])
		_overrides[path] = mod.id


func _is_protected_override(mod: ModInfo, path: String) -> bool:
	if path.begins_with(ModPathsScript.RES_MODS_DIR + "/"):
		return not path.begins_with(ModPathsScript.res_mod_dir(mod.id))
	if path.begins_with("res://scripts/content/"):
		return true
	if path == "res://project.godot":
		return true
	if path.begins_with("res://.godot/"):
		return true
	if path.begins_with("res://scripts/mod/"):
		return true
	if path.begins_with(ModPathsScript.BUILTIN_MODS_DIR + "/") and path.ends_with("/mod.json"):
		return true
	return false


func _cue_tag_prefix(mod: ModInfo) -> String:
	return "Cue.Mod.%s." % ContentNamingScript.to_pascal(String(mod.id))
