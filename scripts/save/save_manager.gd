extends Node

signal slot_list_changed
signal slot_loaded(slot: int)
signal slot_saved(slot: int)
signal active_slot_changed(slot: int)

var _storage: SaveStorage = DiskSaveStorage.new()
var _pipeline: SavePipeline
var _scheduler := SaveScheduler.new()
var _participants: Array[SaveParticipant] = []

var _loading: bool = false
var _active_slot: int = -1
var _player_data: Dictionary = {}
var _play_time_sec: float = 0.0
var _slot_summaries: Array[Dictionary] = []
var _keep_backup_next_save: bool = false
var _last_missing_mods: Array[String] = []
var _global_read_only: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	register_participant(ContainerSaveParticipant.new())
	register_participant(CollectionSaveParticipant.new())
	register_participant(MapBoardSaveParticipant.new())
	_pipeline = SavePipeline.new(_storage, _participants)
	refresh_slot_summaries()
	await get_tree().process_frame
	if get_tree().current_scene == null:
		_enter_read_only("没有主场景（工具模式）", false)
		return
	var missing := _missing_dependencies()
	if not missing.is_empty():
		_enter_read_only("依赖未就绪：%s" % ", ".join(PackedStringArray(missing)), true)


func _process(delta: float) -> void:
	if _active_slot < 0:
		return
	_play_time_sec += delta
	if _loading or _pipeline.is_read_only():
		return
	if _scheduler.advance(delta):
		save_now()


func register_participant(participant: SaveParticipant) -> void:
	if participant == null or _participants.has(participant):
		return
	_participants.append(participant)
	participant.bind_dirty_signals(mark_dirty)
	if _pipeline != null:
		_pipeline = SavePipeline.new(_storage, _participants)


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST and what != NOTIFICATION_APPLICATION_PAUSED:
		return
	if _active_slot >= 0:
		save_now()


func save_now() -> bool:
	if _active_slot < 0:
		return false
	_scheduler.begin_save()
	if _loading or _pipeline.is_read_only():
		return false
	if not _dependencies_ready():
		push_error("存档：依赖尚未就绪，不能写档")
		return false
	var keep_backup := _keep_backup_next_save
	var document := _pipeline.collect(_play_time_sec, _player_data)
	var ok := _pipeline.save_document(_active_slot, document, keep_backup)
	if ok:
		_keep_backup_next_save = false
		_scheduler.on_saved()
		slot_saved.emit(_active_slot)
		_update_slot_summary_from_document(_active_slot, document)
	return ok


func load_slot(slot: int) -> bool:
	if _loading or not SaveStorage.is_valid_slot(slot):
		return false
	if not _dependencies_ready():
		push_error("存档：依赖尚未就绪，不能读档")
		return false
	var block_reason := _block_load_reason()
	if not block_reason.is_empty():
		push_warning("存档：%s" % block_reason)
		return false

	var result := _pipeline.load(slot)
	if result.status == SaveLoadResult.Status.EMPTY:
		return false

	_keep_backup_next_save = result.keep_backup
	_last_missing_mods = result.missing_mods.duplicate()
	var effective_read_only := _global_read_only or result.read_only
	var write_back := _apply_data(result.data, true, slot, effective_read_only) or result.write_back
	if write_back and not effective_read_only:
		save_now()
	slot_loaded.emit(slot)
	return true


func create_new_game(slot: int, player_data: Dictionary) -> bool:
	if _loading or _global_read_only or not SaveStorage.is_valid_slot(slot):
		return false
	if not _dependencies_ready():
		push_error("存档：依赖尚未就绪，不能创建新档")
		return false
	var block_reason := _block_load_reason()
	if not block_reason.is_empty():
		push_warning("存档：%s" % block_reason)
		return false
	refresh_slot_summaries()
	if is_slot_occupied(slot):
		return false
	if _pipeline.has_save(slot):
		push_warning("存档：槽 %d 文件不可读，按空槽覆盖" % (slot + 1))
	_keep_backup_next_save = false
	_last_missing_mods.clear()
	var seed_doc := SaveDocument.build(0.0, player_data)
	_apply_data(seed_doc, false, slot, false, player_data)
	var full_doc := _pipeline.collect(0.0, _player_data)
	if not _pipeline.save_document(slot, full_doc):
		_active_slot = -1
		_player_data = {}
		_play_time_sec = 0.0
		active_slot_changed.emit(-1)
		return false
	_update_slot_summary_from_document(slot, full_doc)
	slot_saved.emit(slot)
	slot_loaded.emit(slot)
	return true


func collect_save_data() -> Dictionary:
	return _pipeline.collect(_play_time_sec, _player_data)


func get_slot_summaries() -> Array[Dictionary]:
	if _slot_summaries.is_empty():
		refresh_slot_summaries()
	var result: Array[Dictionary] = []
	for summary in _slot_summaries:
		result.append(summary.duplicate(true))
	return result


func get_slot_summary(slot: int) -> Dictionary:
	if not SaveStorage.is_valid_slot(slot):
		return {}
	if _slot_summaries.is_empty():
		refresh_slot_summaries()
	return _slot_summaries[slot].duplicate(true)


func first_empty_slot() -> int:
	if _slot_summaries.is_empty():
		refresh_slot_summaries()
	for summary in _slot_summaries:
		if not bool(summary["occupied"]):
			return int(summary["slot"])
	return -1


func is_slot_occupied(slot: int) -> bool:
	if not SaveStorage.is_valid_slot(slot):
		return false
	if _slot_summaries.is_empty():
		refresh_slot_summaries()
	return bool(_slot_summaries[slot]["occupied"])


func has_any_save() -> bool:
	if _slot_summaries.is_empty():
		refresh_slot_summaries()
	for summary in _slot_summaries:
		if bool(summary["occupied"]):
			return true
	return false


func get_active_slot() -> int:
	return _active_slot


func get_player_data() -> Dictionary:
	return _player_data.duplicate(true)


func get_orphaned_records() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for participant in _participants:
		result.append_array(participant.get_orphaned_records())
	return result


func get_save_status() -> Dictionary:
	var missing := _missing_dependencies()
	return {
		"ready": missing.is_empty(),
		"read_only": _pipeline.is_read_only(),
		"global_read_only": _global_read_only,
		"missing_containers": missing,
		"missing_mods": _last_missing_mods.duplicate(),
		"active_slot": _active_slot,
	}


func get_save_path(slot: int) -> String:
	return _pipeline.path(slot)


func delete_slot(slot: int) -> bool:
	if _global_read_only or not SaveStorage.is_valid_slot(slot):
		return false
	var ok := _pipeline.delete(slot)
	if not ok:
		return false
	if slot == _active_slot:
		_active_slot = -1
		_player_data = {}
		_play_time_sec = 0.0
		_keep_backup_next_save = false
		_last_missing_mods.clear()
		_scheduler.reset()
		_pipeline.set_read_only(_global_read_only)
		active_slot_changed.emit(-1)
	_update_slot_summary(slot)
	return true


func mark_dirty(urgent: bool = false) -> void:
	if _active_slot < 0 or _loading or _pipeline.is_read_only():
		return
	_scheduler.mark_dirty(urgent)


func refresh_slot_summaries() -> void:
	_slot_summaries = _pipeline.summaries()
	slot_list_changed.emit()


func _update_slot_summary(slot: int) -> void:
	if not SaveStorage.is_valid_slot(slot):
		return
	if _slot_summaries.size() != SaveStorage.SLOT_COUNT:
		refresh_slot_summaries()
		return
	_slot_summaries[slot] = _pipeline.summary(slot)
	slot_list_changed.emit()


func _update_slot_summary_from_document(slot: int, document: Dictionary) -> void:
	if not SaveStorage.is_valid_slot(slot):
		return
	if _slot_summaries.size() != SaveStorage.SLOT_COUNT:
		refresh_slot_summaries()
		return
	_slot_summaries[slot] = _pipeline.summary_from_document(slot, document)
	slot_list_changed.emit()


func _apply_data(
		data: Dictionary,
		has_disk_data: bool,
		slot: int,
		read_only: bool,
		player_override: Dictionary = {},
) -> bool:
	_loading = true
	_scheduler.reset()
	_pipeline.set_read_only(read_only)
	for participant in _participants:
		participant.prepare_load()
	var write_back := _pipeline.apply(data, has_disk_data)
	_play_time_sec = float(data.get(SaveDocument.KEY_PLAY_TIME, 0.0))
	_player_data = (
			player_override.duplicate(true)
			if not player_override.is_empty()
			else SaveDocument.player_of(data)
	)
	_active_slot = slot
	_loading = false
	for participant in _participants:
		participant.after_load()
	active_slot_changed.emit(slot)
	_update_slot_summary_from_document(slot, data)
	return write_back


func _missing_dependencies() -> Array[String]:
	var missing: Array[String] = []
	for participant in _participants:
		missing.append_array(participant.missing_dependencies())
	return missing


func _dependencies_ready() -> bool:
	return _missing_dependencies().is_empty()


func _block_load_reason() -> String:
	for participant in _participants:
		var reason := participant.block_load_reason()
		if not reason.is_empty():
			return reason
	return ""


func _enter_read_only(reason: String, report_error: bool) -> void:
	_global_read_only = true
	_pipeline.set_read_only(true)
	set_process(false)
	if report_error:
		push_error("存档：%s；本次不读档也不写档" % reason)
