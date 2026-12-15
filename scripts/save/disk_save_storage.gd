class_name DiskSaveStorage
extends SaveStorage

const SAVE_DIR: String = "user://saves"


static func slot_file(slot: int) -> String:
	return "slot_%d.json" % slot


static func slot_path(slot: int) -> String:
	return SAVE_DIR + "/" + slot_file(slot)


static func backup_path(slot: int) -> String:
	return slot_path(slot) + ".bak"


static func temp_path(slot: int) -> String:
	return slot_path(slot) + ".tmp"


static func corrupt_path(slot: int) -> String:
	return slot_path(slot) + ".corrupt"


func read_primary(slot: int) -> Dictionary:
	if not SaveStorage.is_valid_slot(slot):
		return {}
	return _read(slot_path(slot))


func read_backup(slot: int) -> Dictionary:
	if not SaveStorage.is_valid_slot(slot):
		return {}
	return _read(backup_path(slot))


func write(slot: int, data: Dictionary, keep_backup: bool = false) -> bool:
	if is_read_only():
		push_warning("存档：只读模式下禁止写盘")
		return false
	if not SaveStorage.is_valid_slot(slot):
		return false
	if not _ensure_save_dir():
		return false
	var file_name := slot_file(slot)
	var backup_name := file_name + ".bak"
	var temp_name := file_name + ".tmp"
	if not _write_temp_file(temp_name, data):
		return false

	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		push_warning("存档：无法打开目录 %s" % SAVE_DIR)
		return false
	if not _rotate_primary(dir, file_name, backup_name, temp_name, keep_backup):
		return false
	var rename_err := dir.rename(temp_name, file_name)
	if rename_err != OK:
		push_warning("存档：无法写入正式存档（%s）" % error_string(rename_err))
		if not keep_backup and dir.file_exists(backup_name):
			dir.rename(backup_name, file_name)
		return false
	return true


func _write_temp_file(temp_name: String, data: Dictionary) -> bool:
	var temp_file_path := SAVE_DIR + "/" + temp_name
	var file := FileAccess.open(temp_file_path, FileAccess.WRITE)
	if file == null:
		push_warning("存档：无法写入临时文件 %s（%s）" % [temp_file_path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	file.close()
	return true


func _rotate_primary(
		dir: DirAccess,
		file_name: String,
		backup_name: String,
		temp_name: String,
		keep_backup: bool
) -> bool:
	if dir.file_exists(file_name):
		if keep_backup:
			var corrupt_name := file_name + ".corrupt"
			if dir.file_exists(corrupt_name):
				dir.remove(corrupt_name)
			var quarantine_err := dir.rename(file_name, corrupt_name)
			if quarantine_err != OK:
				var remove_err := dir.remove(file_name)
				if remove_err != OK:
					push_warning("存档：无法隔离损坏的主存档（%s）" % error_string(remove_err))
					dir.remove(temp_name)
					return false
		else:
			if dir.file_exists(backup_name):
				dir.remove(backup_name)
			var rotate_err := dir.rename(file_name, backup_name)
			if rotate_err != OK:
				push_warning("存档：无法轮换旧存档（%s）" % error_string(rotate_err))
				dir.remove(temp_name)
				return false
	return true


func delete(slot: int) -> bool:
	if not SaveStorage.is_valid_slot(slot):
		return false
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return true
	var file_name := slot_file(slot)
	var ok := true
	for target in [file_name, file_name + ".bak", file_name + ".tmp", file_name + ".corrupt"]:
		if dir.file_exists(target) and dir.remove(target) != OK:
			ok = false
	return ok


func has_save(slot: int) -> bool:
	if not SaveStorage.is_valid_slot(slot):
		return false
	return FileAccess.file_exists(slot_path(slot)) \
			or FileAccess.file_exists(backup_path(slot))


func path(slot: int) -> String:
	return slot_path(slot)


func _read(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		push_warning("存档：无法读取 %s（%s）" % [file_path, error_string(FileAccess.get_open_error())])
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_warning("存档：%s JSON 解析失败" % file_path)
		return {}
	return parsed as Dictionary


func _ensure_save_dir() -> bool:
	var absolute := ProjectSettings.globalize_path(SAVE_DIR)
	if DirAccess.dir_exists_absolute(absolute):
		return true
	var err := DirAccess.make_dir_recursive_absolute(absolute)
	if err != OK:
		push_warning("存档：无法创建目录 %s（%s）" % [SAVE_DIR, error_string(err)])
		return false
	return true
