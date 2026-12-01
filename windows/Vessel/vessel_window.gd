class_name SoulVesselWindow
extends BaseWindow

const WINDOW_PADDING: int = 16

@onready var inventory_view: InventoryView = $VBox/Contents

var _vessel: SoulVesselData


func _ready() -> void:
	super()
	title = "魂器"
	GBIS.sig_item_activated.connect(_on_item_activated)
	GBIS.sig_inv_item_removed.connect(_on_item_removed)


func open_for(vessel: SoulVesselData) -> void:
	if vessel == null:
		return
	if _vessel == vessel and visible:
		inventory_view.mark_dirty()
		return
	_vessel = vessel
	var contents := vessel.ensure_contents()
	title = vessel.item_name
	inventory_view.bind(contents)
	if not visible:
		_open_window()
	_fit_to_contents(contents)


func _on_item_removed(_inv_name: String, item_data: ItemData) -> void:
	if item_data != _vessel:
		return
	hide()
	_vessel = null


func _on_item_activated(item_data: ItemData) -> void:
	if item_data is SoulVesselData:
		open_for(item_data as SoulVesselData)


func _fit_to_contents(contents: ContainerData) -> void:
	var bounds := Vector2i(get_parent().get_viewport().get_visible_rect().size)
	var want := Vector2i(
		contents.columns * inventory_view.base_size + WINDOW_PADDING,
		contents.rows * inventory_view.base_size + TITLE_BAR_HEIGHT + WINDOW_PADDING
	)
	size = Vector2(
		clampi(want.x, 1, bounds.x),
		clampi(want.y, 1, bounds.y)
	)
	position = _clamp_position(position)
