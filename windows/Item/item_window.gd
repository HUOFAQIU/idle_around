class_name ItemWindow
extends Control

static var instance : ItemWindow

var _grab_offset : Vector2 = Vector2.ZERO
var _grab_offset_cells : Vector2i = Vector2i.ZERO
var _last_base_size : int = 0
var _view : ItemView
var _last_size : Vector2i = Vector2i.ZERO
## 拖拽悬浮图标开放的输出端口方向（上/下/左/右）
@export_flags(
		"上:1",
		"下:2",
		"左:4",
		"右:8"
) var output_ports: int = LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM


func _ready() -> void:
	instance = self
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Inventory.drag_presenter.hold_item_view = hold
	Inventory.drag_presenter.clear_item_view = clear


func _process(_delta: float) -> void:
	if not visible:
		return
	_sync_size()
	_reposition()


func _exit_tree() -> void:
	if instance == self:
		instance = null
	if Inventory.drag_presenter.hold_item_view == Callable(self, "hold"):
		Inventory.drag_presenter.hold_item_view = Callable()
	if Inventory.drag_presenter.clear_item_view == Callable(self, "clear"):
		Inventory.drag_presenter.clear_item_view = Callable()


func get_held_view() -> ItemView:
	if _view != null and is_instance_valid(_view):
		return _view
	return null


func hold(view: ItemView, grab_offset_cells: Vector2i, base_size: int) -> void:
	clear()
	_view = view
	add_child(view)
	_set_mouse_ignore(view)
	view.position = Vector2.ZERO
	_grab_offset_cells = grab_offset_cells
	_update_grab_offset(base_size)
	_sync_size()
	visible = true
	_reposition()


func clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_view = null
	_last_size = Vector2i.ZERO
	_grab_offset_cells = Vector2i.ZERO
	_last_base_size = 0
	visible = false


func _sync_size() -> void:
	if _view == null or not is_instance_valid(_view):
		clear()
		return
	if _view.base_size != _last_base_size and _view.base_size > 0:
		_update_grab_offset(_view.base_size)
	var want := Vector2i(_view.size)
	if want != _last_size and want.x > 0 and want.y > 0:
		_last_size = want
		size = Vector2(want)


func _update_grab_offset(base_size: int) -> void:
	_last_base_size = base_size
	_grab_offset = Vector2(
			base_size * _grab_offset_cells.x + base_size / 2.0,
			base_size * _grab_offset_cells.y + base_size / 2.0
	)


func _reposition() -> void:
	var target := get_viewport().get_mouse_position() - _grab_offset
	if position != target:
		position = target


func _set_mouse_ignore(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_set_mouse_ignore(child)
