class_name ModDiscovery extends RefCounted

enum VisitState {
	UNVISITED,
	VISITING,
	VISITED,
}

const PACK_FILE: String = "content.pck"
const ModPathsScript: GDScript = preload("res://scripts/mod/mod_paths.gd")

var _game_version: String = "0.0.0"
var _is_enabled_fn: Callable
var _record_error_fn: Callable
var _mod_error_fn: Callable
var _record_warning_fn: Callable
var _order_index: Dictionary[StringName, int] = {}


func _init(
		game_version: String,
		is_enabled_fn: Callable,
		record_error_fn: Callable,
		mod_error_fn: Callable,
		record_warning_fn: Callable
) -> void:
	_game_version = game_version
	_is_enabled_fn = is_enabled_fn
	_record_error_fn = record_error_fn
	_mod_error_fn = mod_error_fn
	_record_warning_fn = record_warning_fn


func discover(
		mods: Array[ModInfo],
		mods_by_id: Dictionary[StringName, ModInfo],
		order_index: Dictionary[StringName, int]
) -> void:
	_order_index = order_index
	_discover_mod_root(ModPathsScript.BUILTIN_MODS_DIR, ModInfo.Source.BUILTIN, mods, mods_by_id)
	if _ensure_mods_dir():
		_discover_mod_root(ModPathsScript.USER_MODS_DIR, ModInfo.Source.LOCAL, mods, mods_by_id)
	mods.sort_custom(_sort_by_user_order)


func resolve_dependencies(
		mods: Array[ModInfo],
		mods_by_id: Dictionary[StringName, ModInfo]
) -> void:
	var changed := true
	while changed:
		changed = false
		for mod in mods:
			if mod.load_state != ModInfo.LoadState.PENDING:
				continue
			if _block_if_missing_dependency(mod, mods_by_id):
				changed = true


func sort_enabled(
		mods: Array[ModInfo],
		mods_by_id: Dictionary[StringName, ModInfo]
) -> Array[ModInfo]:
	var sorted: Array[ModInfo] = []
	var states: Dictionary[StringName, int] = {}
	var stack: Array[ModInfo] = []
	for mod in mods:
		if mod.load_state == ModInfo.LoadState.PENDING:
			_visit_mod(mod, mods_by_id, states, stack, sorted)
	return sorted.filter(
			func(mod: ModInfo) -> bool: return mod.load_state == ModInfo.LoadState.PENDING
	)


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


func _sort_by_user_order(a: ModInfo, b: ModInfo) -> bool:
	var a_builtin := a.is_builtin()
	var b_builtin := b.is_builtin()
	if a_builtin != b_builtin:
		return a_builtin
	var a_index: int = _order_index.get(a.id, 0x7fffffff)
	var b_index: int = _order_index.get(b.id, 0x7fffffff)
	if a_index == b_index:
		return String(a.id) < String(b.id)
	return a_index < b_index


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


func _block_if_missing_dependency(
		mod: ModInfo,
		mods_by_id: Dictionary[StringName, ModInfo]
) -> bool:
	for dependency in mod.manifest.dependencies:
		var target: ModInfo = mods_by_id.get(dependency)
		if target == null:
			_block_with_error(mod, "缺少依赖 mod：%s" % dependency)
			return true
		if target.load_state != ModInfo.LoadState.PENDING:
			var reason := "依赖 mod 未启用：%s" if target.is_disabled() else "依赖 mod 不可用：%s"
			_block_with_error(mod, reason % dependency)
			return true
	return false


func _block_with_error(mod: ModInfo, message: String) -> void:
	if mod.is_blocked():
		return
	mod.load_state = ModInfo.LoadState.BLOCKED
	_mod_error_fn.call(mod, message)


func _mark_cycle_blocked(entry: ModInfo, stack: Array[ModInfo]) -> void:
	var start := stack.find(entry)
	if start < 0:
		_block_with_error(entry, "加载顺序存在循环依赖")
		return
	for index in range(start, stack.size()):
		_block_with_error(stack[index], "加载顺序存在循环依赖")


func _can_visit(target: ModInfo) -> bool:
	return target != null and target.load_state == ModInfo.LoadState.PENDING


func _visit_mod(
		mod: ModInfo,
		mods_by_id: Dictionary[StringName, ModInfo],
		states: Dictionary[StringName, int],
		stack: Array[ModInfo],
		sorted: Array[ModInfo]
) -> void:
	var state: int = states.get(mod.id, VisitState.UNVISITED)
	if state == VisitState.VISITED:
		return
	if state == VisitState.VISITING:
		_mark_cycle_blocked(mod, stack)
		return
	states[mod.id] = VisitState.VISITING
	stack.append(mod)
	_visit_dependencies(mod, mods_by_id, states, stack, sorted)
	_visit_load_after(mod, mods_by_id, states, stack, sorted)
	stack.pop_back()
	states[mod.id] = VisitState.VISITED
	if mod.load_state == ModInfo.LoadState.PENDING:
		sorted.append(mod)


func _visit_dependencies(
		mod: ModInfo,
		mods_by_id: Dictionary[StringName, ModInfo],
		states: Dictionary[StringName, int],
		stack: Array[ModInfo],
		sorted: Array[ModInfo]
) -> void:
	for dependency in mod.manifest.dependencies:
		var target: ModInfo = mods_by_id.get(dependency)
		if _can_visit(target):
			_visit_mod(target, mods_by_id, states, stack, sorted)
		if target == null or target.load_state != ModInfo.LoadState.PENDING:
			_block_with_error(mod, "依赖 mod 未能加载：%s" % dependency)


func _visit_load_after(
		mod: ModInfo,
		mods_by_id: Dictionary[StringName, ModInfo],
		states: Dictionary[StringName, int],
		stack: Array[ModInfo],
		sorted: Array[ModInfo]
) -> void:
	for after_id in mod.manifest.load_after:
		var target: ModInfo = mods_by_id.get(after_id)
		if _can_visit(target):
			_visit_mod(target, mods_by_id, states, stack, sorted)
