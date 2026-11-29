class_name ModContentRegistry extends RefCounted

const CONTENT_KIND_SPEC: GDScript = preload("res://scripts/mod/content_kind_spec.gd")
const MOD_PATHS: GDScript = preload("res://scripts/mod/mod_paths.gd")

var soul_entries: Array[ModContentEntry] = []
var monster_entries: Array[ModContentEntry] = []
var vessel_entries: Array[ModContentEntry] = []
var cue_entries: Array[ModContentEntry] = []
var map_entries: Array[ModContentEntry] = []
var item_entries: Array[ModContentEntry] = []
var souls_by_id: Dictionary[StringName, SoulData] = {}
var monsters_by_id: Dictionary[StringName, MonsterData] = {}
var vessels_by_id: Dictionary[StringName, SoulVesselData] = {}
var cue_tags: Dictionary[StringName, bool] = {}
var maps_by_id: Dictionary[StringName, MapData] = {}
var items_by_id: Dictionary[StringName, ItemData] = {}

var _content_paths: Dictionary[String, StringName] = {}
var _validator: ModContentValidator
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


func load_all(sorted_enabled: Array[ModInfo]) -> void:
	for mod in sorted_enabled:
		if mod.loaded:
			_load_mod_content(mod)
	if souls_by_id.is_empty() or monsters_by_id.is_empty():
		_report_warning_fn.call("内容目录为空，检查内置 core mod 是否加载成功")
	_warn_duplicate_skill_ids()


func content_root(mod: ModInfo) -> String:
	if mod.is_builtin():
		if not mod.manifest.content_root.is_empty():
			return mod.manifest.content_root
		return MOD_PATHS.builtin_mod_dir(mod.id)
	if mod.pack_path.is_empty():
		return MOD_PATHS.user_mod_dir(mod.id)
	return MOD_PATHS.res_mod_dir(mod.id)


func _load_mod_content(mod: ModInfo) -> void:
	var known: Dictionary = {}
	for spec in CONTENT_KIND_SPEC.all():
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
	if not path.begins_with(content_root(mod)):
		_mod_error_fn.call(mod, "内容路径越界：%s" % path)
		return
	if not ResourceLoader.exists(path):
		_mod_error_fn.call(mod, "内容不存在：%s" % path)
		return
	if _content_paths.has(path):
		_mod_error_fn.call(mod, "内容路径重复登记：%s（已用于 %s）" % [path, _content_paths[path]])
		return
	var resource := ResourceLoader.load(path)
	if resource == null:
		_mod_error_fn.call(mod, "内容加载失败：%s" % path)
		return

	var content_id := StringName(raw_id)
	var kind := int(spec.get("kind", ContentKind.Kind.SOUL))
	match kind:
		ContentKind.Kind.SOUL:
			_register_soul(mod, kind, content_id, path, resource)
		ContentKind.Kind.MONSTER:
			_register_monster(mod, kind, content_id, path, resource)
		ContentKind.Kind.VESSEL:
			_register_vessel(mod, kind, content_id, path, resource)
		ContentKind.Kind.CUE:
			_register_cue(mod, kind, content_id, path, resource)
		ContentKind.Kind.MAP:
			_register_map(mod, kind, content_id, path, resource)
		ContentKind.Kind.ITEM:
			_register_item(mod, kind, content_id, path, resource)


func _register_soul(
	mod: ModInfo, kind: int, content_id: StringName, path: String, resource: Resource
) -> void:
	if not resource is SoulData:
		_mod_error_fn.call(mod, "魂灵资源类型不对：%s" % path)
		return
	if souls_by_id.has(content_id):
		_mod_error_fn.call(mod, "魂灵 ID 重复：%s" % content_id)
		return
	var soul := resource as SoulData
	soul.content_id = content_id
	var errors_before := int(_error_count_fn.call())
	_validator.normalize_skill_id(mod, soul)
	_validator.validate_soul_vocabulary(mod, soul)
	_validator.validate_soul_tags(mod, soul)
	_validator.validate_skill_steps(mod, soul)
	if int(_error_count_fn.call()) > errors_before:
		return
	souls_by_id[content_id] = soul
	_content_paths[path] = content_id
	soul_entries.append(_make_entry(kind, mod, content_id, path, resource))
	mod.soul_count += 1


func _register_monster(
	mod: ModInfo, kind: int, content_id: StringName, path: String, resource: Resource
) -> void:
	if not resource is MonsterData:
		_mod_error_fn.call(mod, "怪物资源类型不对：%s" % path)
		return
	if monsters_by_id.has(content_id):
		_mod_error_fn.call(mod, "怪物 ID 重复：%s" % content_id)
		return
	var monster := resource as MonsterData
	monster.content_id = content_id
	var errors_before := int(_error_count_fn.call())
	_validator.validate_monster_config(mod, monster)
	if int(_error_count_fn.call()) > errors_before:
		return
	monsters_by_id[content_id] = monster
	_content_paths[path] = content_id
	monster_entries.append(_make_entry(kind, mod, content_id, path, resource))
	mod.monster_count += 1


func _register_vessel(
	mod: ModInfo, kind: int, content_id: StringName, path: String, resource: Resource
) -> void:
	if not resource is SoulVesselData:
		_mod_error_fn.call(mod, "魂器资源类型不对：%s" % path)
		return
	if vessels_by_id.has(content_id):
		_mod_error_fn.call(mod, "魂器 ID 重复：%s" % content_id)
		return
	var vessel := resource as SoulVesselData
	vessel.content_id = content_id
	var errors_before := int(_error_count_fn.call())
	_validator.validate_vessel_config(mod, vessel)
	if int(_error_count_fn.call()) > errors_before:
		return
	vessels_by_id[content_id] = vessel
	_content_paths[path] = content_id
	vessel_entries.append(_make_entry(kind, mod, content_id, path, resource))
	mod.vessel_count += 1


func _register_cue(
	mod: ModInfo, kind: int, content_id: StringName, path: String, resource: Resource
) -> void:
	if not resource is PackedScene:
		_mod_error_fn.call(mod, "Cue 资源不是 PackedScene：%s" % path)
		return
	if cue_tags.has(content_id):
		_mod_error_fn.call(mod, "Cue 标签重复：%s" % content_id)
		return
	cue_tags[content_id] = true
	_content_paths[path] = content_id
	cue_entries.append(_make_entry(kind, mod, content_id, path, resource))
	mod.cue_count += 1


func _register_map(
	mod: ModInfo, kind: int, content_id: StringName, path: String, resource: Resource
) -> void:
	if not resource is MapData:
		_mod_error_fn.call(mod, "地图资源类型不对：%s" % path)
		return
	if maps_by_id.has(content_id):
		_mod_error_fn.call(mod, "地图 ID 重复：%s" % content_id)
		return
	var map_data := resource as MapData
	map_data.content_id = content_id
	maps_by_id[content_id] = map_data
	_content_paths[path] = content_id
	map_entries.append(_make_entry(kind, mod, content_id, path, resource))
	mod.map_count += 1


func _register_item(
	mod: ModInfo, kind: int, content_id: StringName, path: String, resource: Resource
) -> void:
	if not resource is ItemData:
		_mod_error_fn.call(mod, "物品资源类型不对：%s" % path)
		return
	if items_by_id.has(content_id):
		_mod_error_fn.call(mod, "物品 ID 重复：%s" % content_id)
		return
	var item_data := resource as ItemData
	item_data.content_id = content_id
	items_by_id[content_id] = item_data
	_content_paths[path] = content_id
	item_entries.append(_make_entry(kind, mod, content_id, path, resource))
	mod.item_count += 1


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
		return MOD_PATHS.builtin_mod_dir(mod.id)
	return MOD_PATHS.res_mod_dir(mod.id)


func _resolve_content_path(mod: ModInfo, raw_path: String) -> String:
	var canonical := _canonical_content_prefix(mod)
	var root := content_root(mod)
	if raw_path.begins_with(canonical):
		return root + raw_path.trim_prefix(canonical)
	if raw_path.begins_with("res://") or raw_path.begins_with("user://"):
		return raw_path
	return root.path_join(raw_path)


func _warn_duplicate_skill_ids() -> void:
	var skill_sources: Dictionary[StringName, String] = {}
	for soul: SoulData in souls_by_id.values():
		if soul == null or soul.skill == null or soul.skill.id.is_empty():
			continue
		var skill_id := StringName(soul.skill.id)
		var source: String = soul.skill.resource_path
		if source.is_empty():
			source = str(soul.skill.get_instance_id())
		if skill_sources.has(skill_id) and skill_sources[skill_id] != source:
			_report_warning_fn.call("技能 ID 重复「%s」（%s / %s）" % [
				skill_id,
				skill_sources[skill_id],
				source,
			])
			continue
		skill_sources[skill_id] = source
