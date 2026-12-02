class_name MapBoardContent
extends FaceContent

signal battle_requested(slot_index: int)
signal toast_requested(text: String)

const SLOT_TO_CELL: Array[int] = [0, 1, 2, 5, 8, 7, 6, 3]
const DEFAULT_ACCENT: Color = Color("#4fb8ff")
const STONE_SLOT_SIZE: Vector2 = Vector2(78, 26)
const STONE_SLOT_BG := Color(0.08, 0.11, 0.16, 0.94)
const STONE_SLOT_BORDER_EMPTY := Color(0.32, 0.36, 0.42, 0.8)

var _accent_color: Color = DEFAULT_ACCENT
var _slot_entries: Array[MapSlotEntry] = []
var _displayed: Array[MapItemData] = []
var _auto_placing: bool = false
var _stone_buttons: Array[Button] = []
var _stone_menu: PopupMenu
var _active_stone_slot: int = -1

@onready var _drop_slot: MapDropSlot = $Grid/Cell4


func _ready() -> void:
	_displayed.resize(MapBoard.SLOT_COUNT)
	for slot_index in SLOT_TO_CELL.size():
		var cell_index := SLOT_TO_CELL[slot_index]
		var entry := get_node("Grid/Cell%d" % cell_index) as MapSlotEntry
		_slot_entries.append(entry)
		entry.pressed.connect(_on_map_pressed.bind(slot_index))
		entry.eject_requested.connect(_on_map_eject_requested.bind(slot_index))
		entry.set_accent(_accent_color)
	_drop_slot.clicked.connect(_on_drop_slot_clicked)
	_drop_slot.set_accent(_accent_color)
	_build_stone_slots()
	MapBoard.board_changed.connect(_rebuild)
	MapBoard.stones_changed.connect(_refresh_stone_slots)
	_rebuild()
	_refresh_stone_slots()


func setup(index: int, display_name: String, accent: Color) -> void:
	super.setup(index, display_name, accent)
	_accent_color = accent
	for entry in _slot_entries:
		entry.set_accent(accent)
	if is_node_ready() and _drop_slot != null:
		_drop_slot.set_accent(accent)
	_refresh_stone_slots()


func content_id() -> StringName:
	return &"map_board"


func activate_start_button(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= _slot_entries.size():
		return false
	return _slot_entries[slot_index].activate()


func activate_eject(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= _slot_entries.size():
		return false
	return _slot_entries[slot_index].activate_eject()


func activate_drop_slot() -> void:
	_drop_slot.activate()


func _build_stone_slots() -> void:
	var bar := HBoxContainer.new()
	bar.name = "StoneBar"
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.offset_left = -124.0
	bar.offset_top = -34.0
	bar.offset_right = 124.0
	bar.offset_bottom = -6.0
	add_child(bar)

	for slot_index in MapBoard.STONE_SLOT_COUNT:
		var btn := Button.new()
		btn.name = "StoneSlot%d" % slot_index
		btn.custom_minimum_size = STONE_SLOT_SIZE
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_stone_slot_pressed.bind(slot_index))
		bar.add_child(btn)
		_stone_buttons.append(btn)

	_stone_menu = PopupMenu.new()
	_stone_menu.name = "StoneMenu"
	_stone_menu.id_pressed.connect(_on_stone_menu_selected)
	add_child(_stone_menu)


func _refresh_stone_slots() -> void:
	if _stone_buttons.is_empty():
		return
	for slot_index in _stone_buttons.size():
		var btn := _stone_buttons[slot_index]
		var stone_id := MapBoard.get_stone_slot(slot_index)
		var stone := MapStoneCatalog.get_stone(stone_id) if not stone_id.is_empty() else null
		if stone != null:
			btn.text = stone.display_name
			btn.tooltip_text = "\n".join(stone.summary_lines())
		else:
			btn.text = "+ 修饰石"
			btn.tooltip_text = "点击装配已解锁的修饰石"
		var sb := StyleBoxFlat.new()
		sb.bg_color = STONE_SLOT_BG
		sb.border_color = _accent_color if stone != null else STONE_SLOT_BORDER_EMPTY
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		btn.add_theme_stylebox_override("normal", sb)


func _on_stone_slot_pressed(slot_index: int) -> void:
	var unlocked := MapBoard.get_unlocked_stone_ids()
	if unlocked.is_empty() and MapBoard.get_stone_slot(slot_index).is_empty():
		toast_requested.emit("暂无已解锁的修饰石")
		return
	_active_stone_slot = slot_index
	_stone_menu.clear()
	var item_id := 0
	var current_id := MapBoard.get_stone_slot(slot_index)
	if not current_id.is_empty():
		_stone_menu.add_item("卸下当前修饰石", item_id)
		_stone_menu.set_item_metadata(item_id, &"")
		item_id += 1
		_stone_menu.add_separator()
	for id in unlocked:
		var stone := MapStoneCatalog.get_stone(id)
		if stone == null:
			continue
		var label := "%s（%s）" % [stone.display_name, "、".join(stone.summary_lines())]
		_stone_menu.add_item(label, item_id)
		_stone_menu.set_item_metadata(item_id, id)
		item_id += 1
	var btn := _stone_buttons[slot_index]
	var vp := get_viewport()
	if vp != null and vp.is_embedding_subwindows():
		var rect: Rect2 = btn.get_global_rect()
		_stone_menu.position = Vector2i(int(rect.position.x), int(rect.position.y - 4.0))
	else:
		_stone_menu.position = DisplayServer.mouse_get_position() + Vector2i(0, -4)
	_stone_menu.popup()


func _on_stone_menu_selected(id: int) -> void:
	if _active_stone_slot < 0:
		return
	var idx := _stone_menu.get_item_index(id)
	if idx < 0:
		return
	var stone_id := StringName(_stone_menu.get_item_metadata(idx))
	if stone_id.is_empty():
		MapBoard.clear_stone_slot(_active_stone_slot)
	else:
		MapBoard.set_stone_slot(_active_stone_slot, stone_id)


func _rebuild() -> void:
	if not is_node_ready():
		return
	for slot_index in SLOT_TO_CELL.size():
		var item := MapBoard.get_slot(slot_index)
		var was_empty := _displayed[slot_index] == null
		_slot_entries[slot_index].set_map(item)
		if item != null and was_empty:
			_slot_entries[slot_index].play_appear()
		_displayed[slot_index] = item
	_drop_slot.set_pending(MapBoard.get_pending())
	if MapBoard.get_pending() != null and MapBoard.can_place() and not _auto_placing:
		call_deferred("_auto_place_pending")


func _auto_place_pending() -> void:
	if _auto_placing:
		return
	_auto_placing = true
	var result := MapBoard.settle_pending()
	_auto_placing = false
	if result.status == MapPlaceResult.Status.PLACED:
		_play_fly_animation(result.item, result.slot_index)


func _on_drop_slot_clicked() -> void:
	var moving := GBIS.moving_item_service
	if moving.is_dragging():
		var item := moving.moving_item
		if item is MapItemData:
			_try_place_map(item as MapItemData)
		return
	var pending := MapBoard.get_pending()
	if pending == null:
		return
	MapBoard.take_pending()
	moving.begin_detached(pending, Vector2i.ZERO, MapDropSlot.ITEM_BASE_SIZE)


func _try_place_map(item: MapItemData) -> void:
	var moving := GBIS.moving_item_service
	var result := MapBoard.submit(item)
	match result.status:
		MapPlaceResult.Status.PLACED:
			moving.finish()
			_play_fly_animation(result.item, result.slot_index)
		MapPlaceResult.Status.QUEUED:
			moving.finish()
			toast_requested.emit("地图集已满")
		MapPlaceResult.Status.REJECTED:
			toast_requested.emit("地图集已满")


func _on_map_pressed(slot_index: int) -> void:
	battle_requested.emit(slot_index)


func _on_map_eject_requested(slot_index: int) -> void:
	if not MapBoard.eject(slot_index):
		toast_requested.emit("仓库已满，无法退回")


func _play_fly_animation(item: MapItemData, slot_index: int) -> void:
	if slot_index < 0 or slot_index >= _slot_entries.size():
		return
	var entry := _slot_entries[slot_index]
	var flying := ItemView.new(item, MapDropSlot.ITEM_BASE_SIZE)
	flying.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flying.z_index = 50
	add_child(flying)
	var origin := get_global_rect().position
	var start := _drop_slot.get_global_rect().position - origin
	start += (_drop_slot.size - flying.size) * 0.5
	var target := entry.get_global_rect().position - origin
	target += (entry.size - flying.size) * 0.5
	flying.position = start
	var tween := create_tween()
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(flying, "position", target, 0.18)
	tween.tween_property(flying, "scale", Vector2(0.35, 0.35), 0.18)
	tween.tween_property(flying, "modulate:a", 0.0, 0.18)
	tween.chain().tween_callback(flying.queue_free)
