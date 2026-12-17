class_name ItemFocusService
extends RefCounted

signal focused(item: ItemData, container_name: String)
signal focus_lost(item: ItemData)

var _drag: DragController
var current_item_data: ItemData
var current_container_name: String = ""

var _lost_pending: bool = false


func _init(drag: DragController) -> void:
	_drag = drag


func focus_item(item_data: ItemData, container_name: String) -> void:
	if _drag.is_dragging():
		return

	if current_item_data == item_data and current_container_name == container_name:
		_lost_pending = false
		return

	_lost_pending = false
	current_item_data = item_data
	current_container_name = container_name
	focused.emit(item_data, current_container_name)


func item_lose_focus() -> void:
	if not current_item_data:
		return
	_lost_pending = true
	_flush_lost.call_deferred()


func _flush_lost() -> void:
	if not _lost_pending:
		return
	_lost_pending = false
	var lost_item := current_item_data
	current_item_data = null
	current_container_name = ""
	if lost_item != null:
		focus_lost.emit(lost_item)


func lost_by_container_close(container_name: String) -> void:
	if current_container_name != container_name:
		return
	item_lose_focus()
