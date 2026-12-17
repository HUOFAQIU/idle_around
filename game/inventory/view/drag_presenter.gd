class_name DragPresenter
extends RefCounted

var hold_item_view: Callable = Callable()
var clear_item_view: Callable = Callable()

var _view: ItemView


func begin(item_data: ItemData, grab_offset: Vector2i, base_size: int) -> void:
	if is_instance_valid(_view) and not _view.is_inside_tree():
		_view.queue_free()
	_view = null
	if hold_item_view.is_valid():
		_view = ItemView.new(item_data, base_size)
		hold_item_view.call(_view, grab_offset, base_size)


func end() -> void:
	if is_instance_valid(_view) and not _view.is_inside_tree():
		_view.queue_free()
	if clear_item_view.is_valid():
		clear_item_view.call()
	_view = null


func apply_stack_style(
		base_size: int,
		font: Font,
		font_size: int,
		margin: int,
		color: Color
) -> void:
	if not is_instance_valid(_view):
		return
	_view.base_size = base_size
	_view.stack_num_font = font
	_view.stack_num_font_size = font_size
	_view.stack_num_margin = margin
	_view.stack_num_color = color
	_view.queue_redraw()
