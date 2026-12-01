extends RefCounted


static func set_unlock_all(enabled: bool) -> void:
	CollectionDB.set_unlock_all_for_testing(enabled)


static func unlock_all_collection() -> bool:
	return CollectionDB.unlock_all()


static func get_seen_ids(kind: int) -> Array[StringName]:
	return CollectionDB.get_seen_ids(kind)


static func is_seen(kind: int, id: StringName) -> bool:
	return CollectionDB.is_seen(kind, id)
