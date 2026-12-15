class_name SoulVesselWindow
extends BaseWindow

const WINDOW_PADDING: int = 16

var _vessel: SoulVesselData

@onready var inventory_view: InventoryView = $VBox/Contents


func _init() -> void:
	input_ports = LinkPorts.TOP
	output_ports = LinkPorts.NONE


func _ready() -> void:
	super()
	title = "魂器"


func get_vessel() -> SoulVesselData:
	return _vessel


func expected_size() -> Vector2:
	return _popup_size()


func request_close() -> void:
	super()
	_vessel = null


func bind_vessel(vessel: SoulVesselData) -> void:
	if vessel == null:
		return
	if _vessel == vessel and visible:
		inventory_view.mark_dirty()
		return
	_vessel = vessel
	var contents := vessel.ensure_contents()
	title = vessel.item_name
	inventory_view.bind(contents)
	if visible:
		size = _popup_size()
		position = _clamp_position(position)


func _popup_size() -> Vector2:
	if _vessel == null or _vessel.contents == null or inventory_view == null:
		return super()
	var contents := _vessel.contents
	var bounds := _parent_viewport_size()
	var want := Vector2i(
			contents.columns * inventory_view.base_size + WINDOW_PADDING,
			contents.rows * inventory_view.base_size + TITLE_BAR_HEIGHT + WINDOW_PADDING
	)
	return Vector2(
			clampi(want.x, 1, bounds.x),
			clampi(want.y, 1, bounds.y)
	)
