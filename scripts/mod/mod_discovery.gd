class_name ModDiscovery extends RefCounted

const PACK_FILE: String = "content.pck"
const ModPathsScript: GDScript = preload("res://scripts/mod/mod_paths.gd")

var _game_version: String = "0.0.0"
var _is_enabled_fn: Callable
var _record_error_fn: Callable
var _record_warning_fn: Callable


func _init(
		game_version: String,
		is_enabled_fn: Callable,
		record_error_fn: Callable,
		record_warning_fn: Callable
) -> void:
	_game_version = game_version
	_is_enabled_fn = is_enabled_fn
	_record_error_fn = record_error_fn
	_record_warning_fn = record_warning_fn


func discover(
		mods: Array[ModInfo],
		mods_by_id: Dictionary[StringName, ModInfo]
) -> void:
	_discover_mod_root(ModPathsScript.BUILTIN_MODS_DIR, ModInfo.Source.BUILTIN, mods, mods_by_id)
	if _ensure_mods_dir():
		_discover_mod_root(ModPathsScript.USER_MODS_DIR, ModInfo.Source.LOCAL, mods, mods_by_id)


func _ensure_mods_dir() -> bool:
	var global_path := ProjectSettings.globalize_path(ModPathsScript.USER_MODS_DIR)
	if DirAccess.dir_exists_absolute(global_path):
		return true
	var err := DirAccess.make_dir_recursive_absolute(global_path)
	if err != OK:
		_record_error_fn.call("创建 %s 失败（%d）" % [ModPathsScript.USER_MODS_DIR, err])
		return false
	return true


func _discover_mod_root(
		root: String,
		source: ModInfo.Source,
		mods: Array[ModInfo],
		mods_by_id: Dictionary[StringName, ModInfo]
) -> void:
	var dir := DirAccess.open(root)
	if dir == null:
		_record_error_fn.call("无法打开 %s" % root)
		return
	dir.list_dir_begin()
	var folder_name := dir.get_next()
	while not folder_name.is_empty():
		if not folder_name.begins_with(".") and dir.current_is_dir():
			_discover_mod_folder(root.path_join(folder_name), source, mods, mods_by_id)
		folder_name = dir.get_next()
	dir.list_dir_end()


func _discover_mod_folder(
		folder: String,
		source: ModInfo.Source,
		mods: Array[ModInfo],
		mods_by_id: Dictionary[StringName, ModInfo]
) -> void:
	var manifest_path := folder.path_join(ModPathsScript.MANIFEST_FILE)
	if not FileAccess.file_exists(manifest_path):
		return
	var manifest := ModManifest.new()
	if not manifest.load_from_file(manifest_path):
		for message in manifest.errors:
			_record_error_fn.call("%s/%s: %s" % [folder, ModPathsScript.MANIFEST_FILE, message])
		return
	if mods_by_id.has(manifest.id):
		_record_error_fn.call("mod id 重复：%s（%s）" % [manifest.id, folder])
		return
	if not ModManifest.version_in_range(
			_game_version,
			manifest.game_version_min,
			manifest.game_version_max
	):
		_record_error_fn.call("%s 与游戏版本 %s 不兼容（要求 %s ~ %s）" % [
			manifest.id,
			_game_version,
			manifest.game_version_min,
			manifest.game_version_max,
		])
		return
	if not _valid_content_scope(source, manifest):
		return

	var mod := _create_mod_info(manifest, source, folder, manifest_path)

	var pack_path := folder.path_join(PACK_FILE)
	if FileAccess.file_exists(pack_path):
		if source == ModInfo.Source.BUILTIN:
			_record_error_fn.call("%s: 内置 mod 不支持 content.pck，请使用 loose 目录" % manifest.id)
			return
		mod.pack_path = pack_path

	mods.append(mod)
	mods_by_id[mod.id] = mod


func _valid_content_scope(source: ModInfo.Source, manifest: ModManifest) -> bool:
	if source != ModInfo.Source.BUILTIN:
		if manifest.content_namespace == "global":
			_record_error_fn.call("%s: 只有内置 mod 可以使用 content_namespace=global" % manifest.id)
			return false
		if not manifest.content_root.is_empty():
			_record_error_fn.call("%s: 只有内置 mod 可以使用 content_root" % manifest.id)
			return false
	return true


func _create_mod_info(
		manifest: ModManifest,
		source: ModInfo.Source,
		folder: String,
		manifest_path: String
) -> ModInfo:
	var mod := ModInfo.new()
	mod.id = manifest.id
	mod.name = manifest.name
	mod.version = manifest.version
	mod.author = manifest.author
	mod.description = manifest.description
	mod.source = source
	mod.root_path = folder
	mod.manifest_path = manifest_path
	mod.manifest = manifest
	mod.configured_enabled = (
			true if source == ModInfo.Source.BUILTIN else bool(_is_enabled_fn.call(manifest.id))
	)
	mod.load_state = (
			ModInfo.LoadState.PENDING
			if mod.configured_enabled
			else ModInfo.LoadState.DISABLED
	)
	for message in manifest.warnings:
		var warning := "%s: %s" % [manifest.id, message]
		mod.warnings.append(warning)
		_record_warning_fn.call(warning)
	return mod
