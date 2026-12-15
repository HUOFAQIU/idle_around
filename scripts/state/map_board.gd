extends Node

signal board_changed
signal item_removed(slot_index: int)
signal stones_changed
signal stone_unlocked(stone_id: StringName)

const SLOT_COUNT: int = 8
const STONE_SLOT_COUNT: int = 3

var _slots: Array[MapItemData] = []
var _pending: MapItemData
var _stone_slots: Array[StringName] = []
var _unlocked_stones: Dictionary = {}
var _orphaned_unlocked_stones: Array[StringName] = []
var _orphaned_stone_slots: Dictionary[int, StringName] = {}
var _total_kills: int = 0
var _boss_kills: int = 0


func _ready() -> void:
	_slots.resize(SLOT_COUNT)
	_init_stone_slots()


func _init_stone_slots() -> void:
	_stone_slots.resize(STONE_SLOT_COUNT)
	for index in STONE_SLOT_COUNT:
		_stone_slots[index] = &""


func get_slot(slot_index: int) -> MapItemData:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return null
	return _slots[slot_index]


func get_slots() -> Array[MapItemData]:
	return _slots.duplicate()


func get_pending() -> MapItemData:
	return _pending


func first_empty_slot() -> int:
	for index in SLOT_COUNT:
		if _slots[index] == null:
			return index
	return -1


func can_place() -> bool:
	return first_empty_slot() >= 0


func place(item: MapItemData) -> int:
	var slot_index := first_empty_slot()
	if slot_index < 0 or item == null:
		return -1
	_slots[slot_index] = item
	board_changed.emit()
	return slot_index


func place_at(slot_index: int, item: MapItemData) -> bool:
	if slot_index < 0 or slot_index >= SLOT_COUNT or item == null:
		return false
	if _slots[slot_index] != null:
		return false
	_slots[slot_index] = item
	board_changed.emit()
	return true


func submit(item: MapItemData) -> MapPlaceResult:
	if item == null:
		return MapPlaceResult.rejected()
	var slot_index := place(item)
	if slot_index >= 0:
		return MapPlaceResult.placed(item, slot_index)
	if _pending != null:
		return MapPlaceResult.rejected(item)
	set_pending(item)
	return MapPlaceResult.queued(item)


func settle_pending() -> MapPlaceResult:
	if _pending == null:
		return MapPlaceResult.rejected()
	var slot_index := first_empty_slot()
	if slot_index < 0:
		return MapPlaceResult.queued(_pending)
	var item := _pending
	_pending = null
	_slots[slot_index] = item
	board_changed.emit()
	return MapPlaceResult.placed(item, slot_index)


func set_pending(item: MapItemData) -> void:
	if _pending == item:
		return
	_pending = item
	board_changed.emit()


func take_pending() -> MapItemData:
	var item := _pending
	if item == null:
		return null
	_pending = null
	board_changed.emit()
	return item


func take_slot(slot_index: int) -> MapItemData:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return null
	var item := _slots[slot_index]
	if item == null:
		return null
	_slots[slot_index] = null
	item_removed.emit(slot_index)
	board_changed.emit()
	return item


func eject(slot_index: int) -> bool:
	var item := get_slot(slot_index)
	if item == null:
		return false
	if not Warehouse.add_item_instance(item):
		return false
	_slots[slot_index] = null
	item_removed.emit(slot_index)
	board_changed.emit()
	return true


func is_stone_unlocked(stone_id: StringName) -> bool:
	return bool(_unlocked_stones.get(stone_id, false))


func get_unlocked_stone_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for stone in MapStoneCatalog.get_all():
		if is_stone_unlocked(stone.content_id):
			ids.append(stone.content_id)
	return ids


func unlock_stone(stone_id: StringName) -> bool:
	if stone_id.is_empty() or MapStoneCatalog.get_stone(stone_id) == null:
		return false
	if is_stone_unlocked(stone_id):
		return false
	_unlocked_stones[stone_id] = true
	stone_unlocked.emit(stone_id)
	stones_changed.emit()
	return true


func unlock_all_stones() -> void:
	var changed := false
	for stone in MapStoneCatalog.get_all():
		if not is_stone_unlocked(stone.content_id):
			_unlocked_stones[stone.content_id] = true
			stone_unlocked.emit(stone.content_id)
			changed = true
	if changed:
		stones_changed.emit()


func get_stone_slot(slot_index: int) -> StringName:
	if slot_index < 0 or slot_index >= STONE_SLOT_COUNT:
		return &""
	return _stone_slots[slot_index]


func set_stone_slot(slot_index: int, stone_id: StringName) -> bool:
	if slot_index < 0 or slot_index >= STONE_SLOT_COUNT:
		return false
	if stone_id.is_empty():
		return clear_stone_slot(slot_index)
	if not is_stone_unlocked(stone_id) or MapStoneCatalog.get_stone(stone_id) == null:
		return false
	for index in STONE_SLOT_COUNT:
		if index != slot_index and _stone_slots[index] == stone_id:
			_stone_slots[index] = &""
	if _stone_slots[slot_index] == stone_id:
		return true
	_stone_slots[slot_index] = stone_id
	stones_changed.emit()
	return true


func clear_stone_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= STONE_SLOT_COUNT:
		return false
	if _stone_slots[slot_index].is_empty():
		return false
	_stone_slots[slot_index] = &""
	stones_changed.emit()
	return true


func get_stone_progress(stone: MapStoneData) -> Vector2i:
	if stone == null:
		return Vector2i.ZERO
	var cur := _boss_kills if stone.unlock_metric == "boss_kills" else _total_kills
	return Vector2i(mini(cur, stone.unlock_target), maxi(stone.unlock_target, 1))


func record_enemy_kill(tier: int) -> void:
	_total_kills += 1
	if tier == MonsterData.Tier.BOSS:
		_boss_kills += 1
	var unlocked_any := false
	for stone in MapStoneCatalog.get_all():
		if is_stone_unlocked(stone.content_id):
			continue
		var cur := _boss_kills if stone.unlock_metric == "boss_kills" else _total_kills
		if cur >= stone.unlock_target:
			_unlocked_stones[stone.content_id] = true
			stone_unlocked.emit(stone.content_id)
			unlocked_any = true
	if unlocked_any:
		stones_changed.emit()


func build_run_modifiers() -> MapRunModifiers:
	var mods := MapRunModifiers.new()
	var seen: Dictionary = {}
	for stone_id in _stone_slots:
		if stone_id.is_empty() or seen.has(stone_id):
			continue
		seen[stone_id] = true
		var stone := MapStoneCatalog.get_stone(stone_id)
		if stone != null:
			stone.apply_to_modifiers(mods)
	return mods


func export_stone_state() -> Dictionary:
	var unlocked: Array[String] = []
	for id in get_unlocked_stone_ids():
		unlocked.append(String(id))
	for orphan_id in _orphaned_unlocked_stones:
		var text := String(orphan_id)
		if not unlocked.has(text):
			unlocked.append(text)
	var slots: Array[String] = []
	for index in STONE_SLOT_COUNT:
		var stone_id := _stone_slots[index]
		if stone_id.is_empty() and _orphaned_stone_slots.has(index):
			stone_id = _orphaned_stone_slots[index]
		slots.append(String(stone_id))
	return {
		"unlocked": unlocked,
		"slots": slots,
		"total_kills": _total_kills,
		"boss_kills": _boss_kills,
	}


func clear() -> void:
	var changed := _pending != null
	_pending = null
	for index in SLOT_COUNT:
		if _slots[index] != null:
			changed = true
		_slots[index] = null
	var stone_dirty := not _unlocked_stones.is_empty() or _total_kills > 0 or _boss_kills > 0
	for index in STONE_SLOT_COUNT:
		if not _stone_slots[index].is_empty():
			stone_dirty = true
		_stone_slots[index] = &""
	_unlocked_stones.clear()
	_orphaned_unlocked_stones.clear()
	_orphaned_stone_slots.clear()
	_total_kills = 0
	_boss_kills = 0
	if changed:
		board_changed.emit()
	if stone_dirty:
		stones_changed.emit()


func restore(
		slots: Array[MapItemData],
		pending: MapItemData,
		stone_state: Dictionary = {}
) -> void:
	_slots.resize(SLOT_COUNT)
	for index in SLOT_COUNT:
		_slots[index] = slots[index] if index < slots.size() else null
	_pending = pending

	_unlocked_stones.clear()
	_orphaned_unlocked_stones.clear()
	_orphaned_stone_slots.clear()
	_init_stone_slots()
	_total_kills = maxi(0, int(stone_state.get("total_kills", 0)))
	_boss_kills = maxi(0, int(stone_state.get("boss_kills", 0)))
	_restore_unlocked_stones(stone_state)
	_restore_stone_slots(stone_state)
	board_changed.emit()
	stones_changed.emit()


func _restore_unlocked_stones(stone_state: Dictionary) -> void:
	var raw_unlocked: Variant = stone_state.get("unlocked", [])
	if raw_unlocked is Array:
		for entry in raw_unlocked as Array:
			var id := StringName(String(entry))
			if id.is_empty():
				continue
			if MapStoneCatalog.get_stone(id) != null:
				_unlocked_stones[id] = true
			elif not _orphaned_unlocked_stones.has(id):
				_orphaned_unlocked_stones.append(id)


func _restore_stone_slots(stone_state: Dictionary) -> void:
	var raw_slots: Variant = stone_state.get("slots", [])
	if raw_slots is Array:
		var slot_arr := raw_slots as Array
		for index in mini(slot_arr.size(), STONE_SLOT_COUNT):
			var id := StringName(String(slot_arr[index]))
			if id.is_empty():
				continue
			if is_stone_unlocked(id):
				_stone_slots[index] = id
			elif _orphaned_unlocked_stones.has(id):
				_orphaned_stone_slots[index] = id
