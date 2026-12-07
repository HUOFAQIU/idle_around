class_name InventoryWindow
extends BaseWindow

const WAREHOUSE_SCRIPT: GDScript = preload("res://scripts/state/warehouse.gd")
const PAGE_BUTTON_SIZE: Vector2 = Vector2(30, 26)
const STONE_BUTTON_SIZE: Vector2 = Vector2(68, 26)

@onready var inventory_view: InventoryView = $InventoryView
@onready var page_bar: HBoxContainer = $PageBar

var _page_buttons: Array[Button] = []
var _stone_button: Button
var _stone_page: MapStonePage
var _page_group: ButtonGroup = ButtonGroup.new()
var _current_page: int = 0
var _showing_stones: bool = false


func _init() -> void:
	input_ports = LinkPorts.NONE
	output_ports = LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM


func _ready() -> void:
	super()
	title = "仓库窗口"

	_build_stone_page()
	_build_page_bar()
	set_page(0)


func get_page() -> int:
	return _current_page


func is_showing_stones() -> bool:
	return _showing_stones


func set_page(page: int) -> void:
	_showing_stones = false
	page = clampi(page, 0, Warehouse.PAGE_COUNT - 1)
	_current_page = page
	for index in _page_buttons.size():
		_page_buttons[index].set_pressed_no_signal(index == page)
	if _stone_button != null:
		_stone_button.set_pressed_no_signal(false)
	inventory_view.visible = true
	if _stone_page != null:
		_stone_page.visible = false
	var container_name: String = WAREHOUSE_SCRIPT.page_name(page)
	if inventory_view.container_name != container_name:
		inventory_view.change_data_source(container_name)


func show_stones_page() -> void:
	if GBIS.has_moving_item():
		GBIS.moving_item_service.cancel()
	_showing_stones = true
	for btn in _page_buttons:
		btn.set_pressed_no_signal(false)
	if _stone_button != null:
		_stone_button.set_pressed_no_signal(true)
	inventory_view.visible = false
	if _stone_page != null:
		_stone_page.visible = true
		_stone_page.refresh()


func _build_stone_page() -> void:
	_stone_page = MapStonePage.new()
	_stone_page.name = "MapStonePage"
	_stone_page.anchor_left = inventory_view.anchor_left
	_stone_page.anchor_top = inventory_view.anchor_top
	_stone_page.anchor_right = inventory_view.anchor_right
	_stone_page.anchor_bottom = inventory_view.anchor_bottom
	_stone_page.offset_left = inventory_view.offset_left
	_stone_page.offset_top = inventory_view.offset_top
	_stone_page.offset_right = inventory_view.offset_right
	_stone_page.offset_bottom = inventory_view.offset_bottom
	_stone_page.visible = false
	add_child(_stone_page)


func _build_page_bar() -> void:
	page_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_page_group.allow_unpress = false
	for page in Warehouse.PAGE_COUNT:
		var button := Button.new()
		button.text = str(page + 1)
		button.custom_minimum_size = PAGE_BUTTON_SIZE
		button.toggle_mode = true
		button.button_group = _page_group
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(set_page.bind(page))
		page_bar.add_child(button)
		_apply_selected_style(button)
		_page_buttons.append(button)

	_stone_button = Button.new()
	_stone_button.name = "MapStoneTabButton"
	_stone_button.text = "修饰石"
	_stone_button.custom_minimum_size = STONE_BUTTON_SIZE
	_stone_button.toggle_mode = true
	_stone_button.button_group = _page_group
	_stone_button.focus_mode = Control.FOCUS_NONE
	_stone_button.pressed.connect(show_stones_page)
	page_bar.add_child(_stone_button)
	_apply_selected_style(_stone_button)


func _apply_selected_style(button: Button) -> void:
	var pressed_style := button.get_theme_stylebox("pressed").duplicate() as StyleBoxFlat
	if pressed_style == null:
		pressed_style = StyleBoxFlat.new()
	pressed_style.bg_color = GameColors.to_color(GameColors.ACCENT)
	button.add_theme_stylebox_override("pressed", pressed_style)
	button.add_theme_stylebox_override("hover_pressed", pressed_style)
	var text_color := GameColors.to_color(GameColors.ACCENT_TEXT)
	button.add_theme_color_override("font_pressed_color", text_color)
	button.add_theme_color_override("font_hover_pressed_color", text_color)
