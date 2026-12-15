class_name ModContentRegistry extends RefCounted

const ContentKindScript: GDScript = preload("res://scripts/mod/content_kind.gd")
const ContentKindSpecScript: GDScript = preload("res://scripts/mod/content_kind_spec.gd")
const ModInjectionApplierScript = preload("res://scripts/mod/mod_injection_applier.gd")
const ModPathsScript: GDScript = preload("res://scripts/mod/mod_paths.gd")

var _entries_by_kind: Dictionary[int, Array] = {}
var _items_by_kind: Dictionary[int, Dictionary] = {}
var _content_paths: Dictionary[String, StringName] = {}
var _validator: ModContentValidator
var _injection_applier: ModInjectionApplierScript
var _mod_error_fn: Callable
var _error_count_fn: Callable
var _report_warning_fn: Callable


func _init(
		validator: ModContentValidator,
		mod_error_fn: Callable,
		error_count_fn: Callable,
		report_warning_fn: Callable
) -> void:
	_validator = validator
	_mod_error_fn = mod_error_fn
	_error_count_fn = error_count_fn
	_report_warning_fn = report_warning_fn
	_injection_applier = ModInjectionApplierScript.new(get_by_id, _mod_error_fn)
	for spec in ContentKindSpecScript.all():
		var kind := int(spec.get("kind", ContentKindScript.Kind.SOUL))
		var entries: Array[ModContentEntry] = []
		_entries_by_kind[kind] = entries
		_items_by_kind[kind] = {}


func load_all(sorted_enabled: Array[ModInfo]) -> void:
	for mod in sorted_enabled:
		if mod.loaded and not mod.blocked:
			_load_mod_content(mod)
	_injection_applier.apply_all(sorted_enabled)
	if (
			by_id_map(ContentKindScript.Kind.SOUL).is_empty()
			or by_id_map(ContentKindScript.Kind.MONSTER).is_empty()
	):
		_report_warning_fn.call("内容目录为空，检查内置 core mod 是否加载成功")


func entries_of(kind: int) -> Array[ModContentEntry]:
	var result: Array[ModContentEntry] = []
	var stored: Variant = _entries_by_kind.get(kind, [])
	if stored is Array:
		result.assign(stored)
	return result


func by_id_map(kind: int) -> Dictionary:
	return _items_by_kind.get(kind, {})


func get_by_id(kind: int, id: StringName) -> Resource:
	return by_id_map(kind).get(id, null) as Resource


func ids_of(kind: int) -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(by_id_map(kind).keys())
	return ids


func has_id(kind: int, id: StringName) -> bool:
	return by_id_map(kind).has(id)


func content_root(mod: ModInfo) -> String:
	if mod.is_builtin():
		if not mod.manifest.content_root.is_empty():
			return mod.manifest.content_root
		return ModPathsScript.builtin_mod_dir(mod.id)
	if mod.pack_path.is_empty():
		return ModPathsScript.user_mod_dir(mod.id)
	return ModPathsScript.res_mod_dir(mod.id)


func _load_mod_content(mod: ModInfo) -> void:
	var known: Dictionary = {}
	for spec in ContentKindSpecScript.all():
		known[String(spec.get("key", ""))] = true
		_load_content_kind(mod, spec)
	for key in mod.manifest.content.keys():
		if not known.has(String(key)):
			push_warning("ModLoader: %s: 未知 content 段 %s" % [mod.id, key])
	_validator.validate_overrides(mod)


func _load_content_kind(mod: ModInfo, spec: Dictionary) -> void:
	var key := String(spec.get("key", ""))
	var raw_entries: Variant = mod.manifest.content.get(key, [])
	if not raw_entries is Array:
		_mod_error_fn.call(mod, "content.%s 必须是数组" % key)
		return
	for raw_entry in raw_entries:
		if not raw_entry is Dictionary:
			_mod_error_fn.call(mod, "content.%s 条目必须是对象" % key)
			continue
		_load_content_entry(mod, spec, raw_entry as Dictionary)


func _load_content_entry(mod: ModInfo, spec: Dictionary, raw_entry: Dictionary) -> void:
	var key := String(spec.get("key", ""))
	var id_field := String(spec.get("id_field", "id"))
	var path_field := String(spec.get("path_field", "path"))
	var raw_id := String(raw_entry.get(id_field, ""))
	var raw_path := String(raw_entry.get(path_field, ""))
	if raw_id.is_empty() or raw_path.is_empty():
		_mod_error_fn.call(mod, "content.%s 条目缺少 %s / %s" % [key, id_field, path_field])
		return

	if not _validator.validate_content_id(mod, spec, raw_id):
		return

	var path := _resolve_content_path(mod, raw_path).simplify_path()
	var resource := _load_unique_resource(mod, path)
	if resource == null:
		return

	var content_id := StringName(raw_id)
	var kind := int(spec.get("kind", ContentKindScript.Kind.SOUL))
	resource = _instantiate_content(mod, kind, path, resource)
	if resource == null:
		return
	_register_typed_entry(mod, spec, content_id, path, resource)


func _instantiate_content(mod: ModInfo, kind: int, path: String, resource: Resource) -> Resource:
	if kind == ContentKindScript.Kind.SOUL and resource is GDScript:
		var instance: Variant = (resource as GDScript).new()
		if not (instance is SoulData):
			_mod_error_fn.call(mod, "魂灵脚本必须继承 SoulData：%s" % path)
			return null
		resource = instance as Resource
	elif kind == ContentKindScript.Kind.WEATHER and resource is GDScript:
		var weather_instance: Variant = (resource as GDScript).new()
		if not (weather_instance is WeatherDef):
			_mod_error_fn.call(mod, "天气脚本必须继承 WeatherDef：%s" % path)
			return null
		resource = weather_instance as Resource
	return resource


func _load_unique_resource(mod: ModInfo, path: String) -> Resource:
	if not path.begins_with(content_root(mod)):
		_mod_error_fn.call(mod, "内容路径越界：%s" % path)
		return null
	if not ResourceLoader.exists(path):
		_mod_error_fn.call(mod, "内容不存在：%s" % path)
		return null
	if _content_paths.has(path):
		_mod_error_fn.call(mod, "内容路径重复登记：%s（已用于 %s）" % [path, _content_paths[path]])
		return null
	var resource := ResourceLoader.load(path)
	if resource == null:
		_mod_error_fn.call(mod, "内容加载失败：%s" % path)
		return null
	return resource


func _register_typed_entry(
		mod: ModInfo,
		spec: Dictionary,
		content_id: StringName,
		path: String,
		resource: Resource
) -> void:
	var kind := int(spec.get("kind", ContentKindScript.Kind.SOUL))
	var label := String(spec.get("label", "内容"))
	if not _matches_kind_type(kind, resource):
		_mod_error_fn.call(mod, "%s资源类型不对：%s" % [label, path])
		return
	var id_map: Dictionary = _items_by_kind[kind]
	if id_map.has(content_id):
		_mod_error_fn.call(mod, "%s ID 重复：%s" % [label, content_id])
		return

	if "content_id" in resource:
		resource.set("content_id", content_id)
	if resource.has_method("collect_problems"):
		var problems: Array = resource.call("collect_problems")
		for problem in problems:
			_mod_error_fn.call(mod, String(problem))
		if not problems.is_empty():
			return

	id_map[content_id] = resource
	_content_paths[path] = content_id
	(_entries_by_kind[kind] as Array).append(_make_entry(kind, mod, content_id, path, resource))
	mod.increment_count(kind)


func _matches_kind_type(kind: int, resource: Resource) -> bool:
	match kind:
		ContentKindScript.Kind.SOUL:
			return resource is SoulData
		ContentKindScript.Kind.MONSTER:
			return resource is MonsterData
		ContentKindScript.Kind.VESSEL:
			return resource is SoulVesselData
		ContentKindScript.Kind.WEATHER:
			return resource is WeatherDef
		ContentKindScript.Kind.CUE:
			return resource is PackedScene or resource is BattleCueDef
		ContentKindScript.Kind.MAP:
			return resource is MapData
		ContentKindScript.Kind.ITEM:
			return resource is ItemData
		ContentKindScript.Kind.STONE:
			return resource is MapStoneData
		_:
			return false


func _make_entry(
		kind: int,
		mod: ModInfo,
		content_id: StringName,
		path: String,
		resource: Resource
) -> ModContentEntry:
	var entry := ModContentEntry.new()
	entry.kind = kind as ContentKind.Kind
	entry.mod_id = mod.id
	entry.content_id = content_id
	entry.path = path
	entry.resource = resource
	return entry


func _canonical_content_prefix(mod: ModInfo) -> String:
	if mod.is_builtin():
		return ModPathsScript.builtin_mod_dir(mod.id)
	return ModPathsScript.res_mod_dir(mod.id)


func _resolve_content_path(mod: ModInfo, raw_path: String) -> String:
	var canonical := _canonical_content_prefix(mod)
	var root := content_root(mod)
	if raw_path.begins_with(canonical):
		return root + raw_path.trim_prefix(canonical)
	if raw_path.begins_with("res://") or raw_path.begins_with("user://"):
		return raw_path
	return root.path_join(raw_path)
