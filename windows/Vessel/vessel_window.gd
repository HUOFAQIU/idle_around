class_name SoulVesselWindow
extends BaseWindow

const WINDOW_PADDING: int = 16

@onready var inventory_view: InventoryView = $VBox/Contents

var _vessel: SoulVesselData


func _ready() -> void:
	super()
	title = "魂器"
	GBIS.sig_inv_item_removed.connect(_on_item_removed)


func _exit_tree() -> void:
	if GBIS.sig_inv_item_removed.is_connected(_on_item_removed):
		GBIS.sig_inv_item_removed.disconnect(_on_item_removed)


func get_vessel() -> SoulVesselData:
	return _vessel


func request_close() -> void:
	super()
	_vessel = null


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
	request_close()


func _fit_to_contents(contents: ContainerData) -> void:
	var bounds := _parent_viewport_size()
	var want := Vector2i(
		contents.columns * inventory_view.base_size + WINDOW_PADDING,
		contents.rows * inventory_view.base_size + TITLE_BAR_HEIGHT + WINDOW_PADDING
	)
	size = Vector2(
		clampi(want.x, 1, bounds.x),
		clampi(want.y, 1, bounds.y)
	)
	position = _clamp_position(position)
