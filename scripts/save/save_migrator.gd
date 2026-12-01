class_name SaveMigrator
extends RefCounted

const MIN_SUPPORTED_VERSION: int = 2

var _steps: Dictionary[int, Callable] = {}


static func create_default() -> SaveMigrator:
	var migrator := new()
	migrator.register_step(2, _migrate_v2_to_v3)
	return migrator


func register_step(from_version: int, step_fn: Callable) -> void:
	_steps[from_version] = step_fn


func can_migrate(from_version: int, target_version: int = SaveDocument.VERSION) -> bool:
	if from_version < MIN_SUPPORTED_VERSION or from_version > target_version:
		return false
	var current := from_version
	while current < target_version:
		if not _steps.has(current):
			return false
		current += 1
	return true


func migrate(data: Dictionary, target_version: int = SaveDocument.VERSION) -> Dictionary:
	var current := SaveDocument.version_of(data)
	if not can_migrate(current, target_version):
		return {}
	var working: Dictionary = data.duplicate(true)
	while current < target_version:
		var step_fn: Callable = _steps[current]
		var next_data: Variant = step_fn.call(working)
		if not next_data is Dictionary:
			return {}
		working = next_data as Dictionary
		current += 1
		working[SaveDocument.KEY_VERSION] = current
	return working


static func _migrate_v2_to_v3(data: Dictionary) -> Dictionary:
	if not data.has(SaveDocument.KEY_MODS) or not data[SaveDocument.KEY_MODS] is Array:
		data[SaveDocument.KEY_MODS] = []
	var collection: Variant = data.get(SaveDocument.KEY_COLLECTION, {})
	if collection is Dictionary:
		var col_dict := collection as Dictionary
		if not col_dict.has("vessels"):
			col_dict["vessels"] = []
		data[SaveDocument.KEY_COLLECTION] = col_dict
	var map_board: Variant = data.get(SaveDocument.KEY_MAP_BOARD, {})
	if map_board is Dictionary:
		var board_dict := map_board as Dictionary
		if not board_dict.has("stones"):
			board_dict["stones"] = {}
		data[SaveDocument.KEY_MAP_BOARD] = board_dict
	return data
