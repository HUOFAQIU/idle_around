class_name SaveLoadResult
extends RefCounted

enum Status {
	LOADED,
	EMPTY,
}

var status: Status = Status.EMPTY
var data: Dictionary = {}
var write_back: bool = false
var keep_backup: bool = false
var read_only: bool = false
var migrated_from: int = 0
var missing_mods: Array[String] = []


func _init(
		p_status: Status,
		p_data: Dictionary = {},
		p_write_back: bool = false,
		p_keep_backup: bool = false,
		p_read_only: bool = false,
		p_migrated_from: int = 0,
		p_missing_mods: Array[String] = [],
) -> void:
	status = p_status
	data = p_data
	write_back = p_write_back
	keep_backup = p_keep_backup
	read_only = p_read_only
	migrated_from = p_migrated_from
	missing_mods = p_missing_mods.duplicate()


static func empty() -> SaveLoadResult:
	return SaveLoadResult.new(Status.EMPTY)


static func loaded(
		p_data: Dictionary,
		p_write_back: bool,
		p_keep_backup: bool,
		p_read_only: bool,
		p_migrated_from: int = 0,
		p_missing_mods: Array[String] = [],
) -> SaveLoadResult:
	return SaveLoadResult.new(
			Status.LOADED,
			p_data,
			p_write_back,
			p_keep_backup,
			p_read_only,
			p_migrated_from,
			p_missing_mods)
