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


static func empty() -> SaveLoadResult:
	return SaveLoadResult.new()


static func loaded(document: Dictionary, missing: Array[String]) -> SaveLoadResult:
	var result := SaveLoadResult.new()
	result.status = Status.LOADED
	result.data = document
	result.missing_mods = missing.duplicate()
	return result
