class_name ModContentValidator
extends RefCounted

const ContentNamingScript: GDScript = preload("res://scripts/mod/content_naming.gd")
const ModPathsScript: GDScript = preload("res://scripts/mod/mod_paths.gd")

var _report_error: Callable
var _content_root_of: Callable
var _overrides: Dictionary = {}


func _init(report_error: Callable, content_root_of: Callable) -> void:
	_report_error = report_error
	_content_root_of = content_root_of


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
		if _is_protected_override(path):
			_report_error.call(mod, "不允许覆盖受保护路径：%s" % path)
			valid = false
	return valid


func validate_overrides(mod: ModInfo) -> void:
	for raw_path in mod.manifest.overrides:
		var path := raw_path.simplify_path()
		if not path.begins_with("res://") or _is_protected_override(path):
			continue
		if not ResourceLoader.exists(path):
			_report_error.call(mod, "override 目标不存在：%s" % path)
			continue
		if _overrides.has(path) and _overrides[path] != mod.id:
			_report_error.call(mod, "override 路径已被 %s 覆盖：%s" % [_overrides[path], path])
		_overrides[path] = mod.id


func _is_protected_override(path: String) -> bool:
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
