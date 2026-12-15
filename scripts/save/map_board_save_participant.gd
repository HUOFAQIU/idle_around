class_name MapBoardSaveParticipant
extends SaveParticipant

var _orphans: Array[Dictionary] = []
var _mark_dirty: Callable


static func _encode(item: MapItemData) -> Variant:
	if item == null:
		return null
	var record := SaveCodec.encode_item(item)
	if record.is_empty():
		return null
	return record


static func _first_empty(slots: Array[MapItemData]) -> int:
	for index in slots.size():
		if slots[index] == null:
			return index
	return -1


func collect_into(document: Dictionary) -> void:
	var slots: Array = []
	for index in MapBoard.SLOT_COUNT:
		slots.append(_encode(MapBoard.get_slot(index)))
	document[SaveDocument.KEY_MAP_BOARD] = {
		"slots": slots,
		"pending": _encode(MapBoard.get_pending()),
		"orphaned": _orphans.duplicate(true),
		"stones": MapBoard.export_stone_state(),
	}


func apply_from(document: Dictionary, _has_disk_data: bool) -> bool:
	_orphans.clear()
	var slots: Array[MapItemData] = []
	slots.resize(MapBoard.SLOT_COUNT)
	var pending: MapItemData
	var stone_state: Dictionary = {}

	var raw: Variant = document.get(SaveDocument.KEY_MAP_BOARD, {})
	if raw is Dictionary:
		var data := raw as Dictionary
		var raw_slots: Variant = data.get("slots", [])
		if raw_slots is Array:
			var slot_records := raw_slots as Array
			for index in mini(slot_records.size(), MapBoard.SLOT_COUNT):
				slots[index] = _decode(slot_records[index], index, false)
		pending = _decode(data.get("pending", null), -1, true)
		_collect_old_orphans(data.get("orphaned", []))
		var raw_stones: Variant = data.get("stones", {})
		if raw_stones is Dictionary:
			stone_state = raw_stones as Dictionary

	var before_orphans := _orphans.size()
	pending = _restore_old_orphans(slots, pending)
	MapBoard.restore(slots, pending, stone_state)
	return _orphans.size() < before_orphans


func _decode(record: Variant, slot_index: int, is_pending: bool) -> MapItemData:
	if not record is Dictionary:
		return null
	var record_data := record as Dictionary
	var item := SaveCodec.decode_item(record_data)
	if item is MapItemData:
		return item as MapItemData
	_append_orphan(record_data, slot_index, is_pending)
	return null


func _collect_old_orphans(raw: Variant) -> void:
	if not raw is Array:
		return
	for entry in raw as Array:
		if entry is Dictionary:
			_orphans.append((entry as Dictionary).duplicate(true))


func _restore_old_orphans(
		slots: Array[MapItemData],
		pending: MapItemData,
) -> MapItemData:
	var remaining: Array[Dictionary] = []
	for entry in _orphans:
		var record: Variant = entry.get("record", {})
		var item: ItemData = null
		if record is Dictionary:
			item = SaveCodec.decode_item(record as Dictionary)
		if not item is MapItemData:
			remaining.append(entry)
			continue
		var slot_index := int(entry.get("slot", -1))
		var is_pending := bool(entry.get("pending", false))
		if is_pending and pending == null:
			pending = item as MapItemData
			continue
		var free_slot := _restorable_slot(slots, slot_index)
		if free_slot >= 0:
			slots[free_slot] = item as MapItemData
		elif pending == null:
			pending = item as MapItemData
		else:
			remaining.append(entry)
	_orphans = remaining
	return pending


func _restorable_slot(slots: Array[MapItemData], slot_index: int) -> int:
	if slot_index >= 0 and slot_index < MapBoard.SLOT_COUNT \
			and slots[slot_index] == null:
		return slot_index
	return _first_empty(slots)


func _append_orphan(record: Dictionary, slot_index: int, is_pending: bool) -> void:
	_orphans.append({
		"slot": slot_index,
		"pending": is_pending,
		"record": record.duplicate(true),
	})


func get_orphaned_records() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _orphans:
		result.append(entry.duplicate(true))
	return result


func bind_dirty_signals(mark_dirty: Callable) -> void:
	_mark_dirty = mark_dirty
	if not MapBoard.board_changed.is_connected(_on_map_board_changed):
		MapBoard.board_changed.connect(_on_map_board_changed)
	if not MapBoard.stones_changed.is_connected(_on_map_board_changed):
		MapBoard.stones_changed.connect(_on_map_board_changed)
	if not MapBoard.stone_unlocked.is_connected(_on_stone_unlocked):
		MapBoard.stone_unlocked.connect(_on_stone_unlocked)


func _on_map_board_changed() -> void:
	if _mark_dirty.is_valid():
		_mark_dirty.call(false)


func _on_stone_unlocked(_stone_id: StringName) -> void:
	if _mark_dirty.is_valid():
		_mark_dirty.call(true)
