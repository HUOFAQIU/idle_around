extends DiskSaveStorage

const SLOT: int = SaveStorage.SLOT_COUNT - 1

var lose_temp_after_rotation: bool = false
var injected: bool = false


static func is_isolated() -> bool:
	var root := OS.get_environment("IDLE_AROUND_SCENARIO_ROOT").replace("\\", "/").simplify_path()
	if root.is_empty() or not root.is_absolute_path():
		return false
	var primary := ProjectSettings.globalize_path(slot_path(SLOT)).simplify_path()
	return primary.begins_with(root + "/") and FileAccess.file_exists(
			root.path_join(".idle_around_scenario_root")
	)


static func slot_is_empty() -> bool:
	for entry in [slot_path(SLOT), backup_path(SLOT), temp_path(SLOT), corrupt_path(SLOT)]:
		if FileAccess.file_exists(entry) or DirAccess.dir_exists_absolute(entry):
			return false
	return true


static func primary_bytes() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(slot_path(SLOT))


static func backup_bytes() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(backup_path(SLOT))


static func block_temp() -> Error:
	return DirAccess.make_dir_absolute(ProjectSettings.globalize_path(temp_path(SLOT)))


static func unblock_temp() -> Error:
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path(SLOT)))


static func corrupt_primary() -> bool:
	var file := FileAccess.open(slot_path(SLOT), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string("{")
	file.close()
	return primary_bytes() == "{".to_utf8_buffer()


static func quarantined_text() -> String:
	return FileAccess.get_file_as_string(corrupt_path(SLOT))


func _rotate_primary(
		dir: DirAccess, file_name: String, backup_name: String, temp_name: String, keep_backup: bool
) -> bool:
	if not super._rotate_primary(dir, file_name, backup_name, temp_name, keep_backup):
		return false
	if not lose_temp_after_rotation:
		return true
	# why: 在真实轮换完成后移走临时文件，让正式写入路径执行改名失败与回滚。
	injected = dir.file_exists(backup_name) and dir.remove(temp_name) == OK
	return injected
