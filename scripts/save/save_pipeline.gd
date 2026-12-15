class_name SavePipeline
extends RefCounted

const SaveMigratorScript = preload("res://scripts/save/save_migrator.gd")

var _storage: SaveStorage
var _participants: Array[SaveParticipant] = []
var _migrator: SaveMigratorScript


func _init(
		storage: SaveStorage,
		participants: Array[SaveParticipant] = [],
		migrator: SaveMigratorScript = null,
) -> void:
	_storage = storage
	_migrator = migrator if migrator != null else SaveMigratorScript.create_default()
	for participant in participants:
		_participants.append(participant)


func collect(play_time_sec: float, player_data: Dictionary = {}) -> Dictionary:
	var document := SaveDocument.build(play_time_sec, player_data)
	for participant in _participants:
		participant.collect_into(document)
	return document


func apply(document: Dictionary, has_disk_data: bool) -> bool:
	var write_back := false
	for participant in _participants:
		if participant.apply_from(document, has_disk_data):
			write_back = true
	for participant in _participants:
		if participant.finish_load():
			write_back = true
	return write_back


func save_document(slot: int, document: Dictionary, keep_backup: bool = false) -> bool:
	if not SaveStorage.is_valid_slot(slot):
		return false
	return _storage.write(slot, document, keep_backup)


func save(
		slot: int,
		play_time_sec: float,
		player_data: Dictionary = {},
		keep_backup: bool = false,
) -> bool:
	return save_document(slot, collect(play_time_sec, player_data), keep_backup)


func load(slot: int) -> SaveLoadResult:
	if not SaveStorage.is_valid_slot(slot):
		return SaveLoadResult.empty()
	var data := _storage.read_primary(slot)
	var needs_rewrite := false
	if data.is_empty():
		data = _storage.read_backup(slot)
		if not data.is_empty():
			push_warning("存档：槽 %d 主文件不可用，已回退到备份" % (slot + 1))
			needs_rewrite = true
	if data.is_empty():
		return SaveLoadResult.empty()
	var version := SaveDocument.version_of(data)
	if version <= 0:
		push_warning("存档：槽 %d 缺少版本号" % (slot + 1))
		return SaveLoadResult.empty()
	var read_only := false
	var migrated_from: int = 0
	if version > SaveDocument.VERSION:
		push_warning("存档：版本 %d 高于当前 %d，只读不覆盖" % [version, SaveDocument.VERSION])
		read_only = true
	elif version < SaveDocument.VERSION:
		if not _migrator.can_migrate(version, SaveDocument.VERSION):
			push_warning("存档：版本 %d 低于当前 %d 且不支持迁移，已忽略旧版存档" % [version, SaveDocument.VERSION])
			return SaveLoadResult.empty()
		var migrated := _migrator.migrate(data, SaveDocument.VERSION)
		if migrated.is_empty():
			push_warning("存档：槽 %d 从版本 %d 迁移失败" % [slot + 1, version])
			return SaveLoadResult.empty()
		data = migrated
		migrated_from = version
		needs_rewrite = true
	var result := SaveLoadResult.loaded(data, _warn_missing_mods(data, slot))
	result.read_only = read_only
	result.migrated_from = migrated_from
	result.write_back = needs_rewrite
	result.keep_backup = needs_rewrite
	return result


func _warn_missing_mods(data: Dictionary, slot: int) -> Array[String]:
	var missing_mods := SaveDocument.missing_mods_of(data)
	if not missing_mods.is_empty():
		push_warning("存档：槽 %d 缺少以下 Mod：%s" % [slot + 1, ", ".join(PackedStringArray(missing_mods))])
	return missing_mods


func delete(slot: int) -> bool:
	return _storage.delete(slot)


func has_save(slot: int) -> bool:
	return _storage.has_save(slot)


func path(slot: int) -> String:
	return _storage.path(slot)


func set_read_only(on: bool) -> void:
	_storage.set_read_only(on)


func is_read_only() -> bool:
	return _storage.is_read_only()


func summary(slot: int) -> Dictionary:
	if not SaveStorage.is_valid_slot(slot):
		return {}
	return _make_summary(slot, _read_slot_data(slot))


func summary_from_document(slot: int, document: Dictionary) -> Dictionary:
	if not SaveStorage.is_valid_slot(slot):
		return {}
	if SaveDocument.version_of(document) <= 0:
		return _make_summary(slot, {})
	return _make_summary(slot, document)


func summaries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for slot in SaveStorage.SLOT_COUNT:
		result.append(summary(slot))
	return result


func _read_slot_data(slot: int) -> Dictionary:
	var data := _storage.read_primary(slot)
	if data.is_empty():
		data = _storage.read_backup(slot)
	if SaveDocument.version_of(data) <= 0:
		return {}
	return data


func _make_summary(slot: int, data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {
			"slot": slot,
			"occupied": false,
			"version": 0,
			"compatible": true,
			"read_only": false,
			"needs_migration": false,
			"missing_mods": [],
			"player": {},
			"saved_at": 0,
			"play_time": 0.0,
		}
	var version := SaveDocument.version_of(data)
	var read_only := version > SaveDocument.VERSION
	var needs_migration := version < SaveDocument.VERSION and _migrator.can_migrate(
			version,
			SaveDocument.VERSION
	)
	var compatible := version == SaveDocument.VERSION or read_only or needs_migration
	return {
		"slot": slot,
		"occupied": true,
		"version": version,
		"compatible": compatible,
		"read_only": read_only,
		"needs_migration": needs_migration,
		"missing_mods": SaveDocument.missing_mods_of(data),
		"player": SaveDocument.player_of(data),
		"saved_at": int(data.get(SaveDocument.KEY_SAVED_AT, 0)),
		"play_time": float(data.get(SaveDocument.KEY_PLAY_TIME, 0.0)),
	}
