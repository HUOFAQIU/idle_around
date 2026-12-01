class_name SaveParticipant extends RefCounted


func collect_into(_document: Dictionary) -> void:
	pass


func apply_from(_document: Dictionary, _has_disk_data: bool) -> bool:
	return false


func finish_load() -> bool:
	return false


func missing_dependencies() -> Array[String]:
	return []


func block_load_reason() -> String:
	return ""


func prepare_load() -> void:
	pass


func after_load() -> void:
	pass


func bind_dirty_signals(_mark_dirty: Callable) -> void:
	pass


func get_orphaned_records() -> Array[Dictionary]:
	return []
