@tool
extends BaseContainerView
class_name ShopView

@export var goods: Array[ItemData]


func grid_hover(grid_id: Vector2i) -> void:
	if not GBIS.moving_item_service.is_dragging():
		var data: ItemData = GBIS.shop_service.find_item_data_by_grid(container_name, grid_id)
		if data:
			GBIS.item_focus_service.focus_item(data, container_name)
		return

	_apply_drag_ghost_style()


func grid_lose_hover(_grid_id: Vector2i) -> void:
	GBIS.item_focus_service.item_lose_focus()


func _handle_grid_input(grid_id: Vector2i, event: InputEvent) -> void:
	if event.is_action_pressed(GBIS.input_click):
		var offset: Vector2i = _cell_offset_map.get(grid_id, Vector2i.ZERO)
		handle_grid_click(grid_id, offset, base_size)


func handle_grid_click(grid_id: Vector2i, _offset: Vector2i, _base_size: int) -> void:
	if GBIS.moving_item_service.is_dragging():
		GBIS.moving_item_service.sell_dragged()
		return
	var item := GBIS.shop_service.find_item_data_by_grid(container_name, grid_id)
	GBIS.shop_service.buy(container_name, item)


func _ready() -> void:
	if Engine.is_editor_hint():
		call_deferred("_recalculate_size")
		return

	if not container_name:
		push_error("Shop must have a name.")
		return

	var ret := GBIS.shop_service.regist(container_name, container_columns, container_rows, true)

	if is_visible_in_tree() and not GBIS.opened_containers.has(container_name):
		GBIS.opened_containers.append(container_name)

	container_columns = ret.columns
	container_rows = ret.rows

	GBIS.shop_service.get_container(container_name).clear()
	GBIS.shop_service.load_goods(container_name, goods)

	mouse_filter = Control.MOUSE_FILTER_STOP
	_init_item_container()
	mouse_exited.connect(_on_mouse_exited)
	GBIS.sig_inv_refresh.connect(mark_dirty)
	visibility_changed.connect(_on_visible_changed)

	if not stack_num_font:
		stack_num_font = get_theme_font("font")

	mark_dirty()
