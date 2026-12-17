@tool
class_name ShopView
extends BaseContainerView

@export var goods: Array[ItemData]


func _ready() -> void:
	if Engine.is_editor_hint():
		call_deferred("_recalculate_size")
		return

	if not container_name:
		push_error("Shop must have a name.")
		return

	_bound_container = Inventory.shop_service.regist(
			container_name, container_columns, container_rows, true
	)

	if is_visible_in_tree() and not Inventory.opened_containers.has(container_name):
		Inventory.opened_containers.append(container_name)

	container_columns = _bound_container.columns
	container_rows = _bound_container.rows

	_bound_container.clear()
	Inventory.shop_service.load_goods(_bound_container, goods)

	mouse_filter = Control.MOUSE_FILTER_STOP
	_init_item_container()
	mouse_exited.connect(_on_mouse_exited)
	Inventory.sig_inv_refresh.connect(mark_dirty)
	visibility_changed.connect(_on_visible_changed)

	if not stack_num_font:
		stack_num_font = get_theme_font("font")

	mark_dirty()


func grid_hover(grid_id: Vector2i) -> void:
	if not Inventory.drag_controller.is_dragging():
		var data: ItemData = _container_data().find_item_data_by_grid(grid_id)
		if data:
			Inventory.item_focus_service.focus_item(data, container_name)
		return

	_apply_drag_ghost_style()


func grid_lose_hover(_grid_id: Vector2i) -> void:
	Inventory.item_focus_service.item_lose_focus()


func _handle_grid_input(grid_id: Vector2i, event: InputEvent) -> void:
	if event.is_action_pressed(Inventory.input_click):
		var offset: Vector2i = _cell_offset_map.get(grid_id, Vector2i.ZERO)
		handle_grid_click(grid_id, offset, base_size)


func handle_grid_click(grid_id: Vector2i, _offset: Vector2i, _base_size: int) -> void:
	if Inventory.drag_controller.is_dragging():
		Inventory.drag_controller.sell_dragged()
		return
	var item := _container_data().find_item_data_by_grid(grid_id)
	Inventory.shop_service.buy(item)
