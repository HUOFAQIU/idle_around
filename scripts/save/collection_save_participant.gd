class_name CollectionSaveParticipant extends SaveParticipant

var _mark_dirty: Callable


func collect_into(document: Dictionary) -> void:
	document[SaveDocument.KEY_COLLECTION] = CollectionDB.to_save_data()


func apply_from(document: Dictionary, has_disk_data: bool) -> bool:
	var collection_data: Variant = document.get(SaveDocument.KEY_COLLECTION)
	if has_disk_data and collection_data is Dictionary:
		CollectionDB.apply_save_data(collection_data)
	else:
		CollectionDB.apply_save_data({})
	return false


func bind_dirty_signals(mark_dirty: Callable) -> void:
	_mark_dirty = mark_dirty
	if not CollectionDB.entry_unlocked.is_connected(_on_collection_unlocked):
		CollectionDB.entry_unlocked.connect(_on_collection_unlocked)


func _on_collection_unlocked(_kind: int, _id: StringName) -> void:
	if _mark_dirty.is_valid():
		_mark_dirty.call(true)
