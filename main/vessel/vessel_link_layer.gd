class_name VesselLinkLayer
extends Control

signal links_changed

const NORMAL_WIDTH: float = 2.0
const HIGHLIGHT_WIDTH: float = 3.0
const OUTLINE_EXTRA: float = 2.0
const NORMAL_DOT_RADIUS: float = 3.5
const HIGHLIGHT_DOT_RADIUS: float = 4.5
const NORMAL_ALPHA: float = 0.45
const HIGHLIGHT_ALPHA: float = 0.95
const NORMAL_OUTLINE_ALPHA: float = 0.35
const HIGHLIGHT_OUTLINE_ALPHA: float = 0.75

var _controller: VesselWindowController
var _anchors: VesselAnchorRegistry
var _panel_manager: PanelManager
var _links: Array[VesselLink] = []
var _passthrough_polygons: Array[PackedVector2Array] = []
var _revision: int = 0
var _dirty: bool = false
var _sync_queued: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not item_rect_changed.is_connected(mark_dirty):
		item_rect_changed.connect(mark_dirty)


func _exit_tree() -> void:
	_disconnect_sources()


func setup(
		controller: VesselWindowController,
		anchors: VesselAnchorRegistry,
		panel_manager: PanelManager
) -> void:
	_disconnect_sources()
	_controller = controller
	_anchors = anchors
	_panel_manager = panel_manager
	_connect_sources()
	mark_dirty()


func get_links() -> Array[VesselLink]:
	return _links


func get_revision() -> int:
	return _revision


func get_passthrough_polygons() -> Array[PackedVector2Array]:
	if _dirty:
		sync_links()
	return _passthrough_polygons


func mark_dirty() -> void:
	_dirty = true
	if _sync_queued or not is_inside_tree():
		return
	_sync_queued = true
	_flush_dirty.call_deferred()


func sync_links() -> void:
	_dirty = false
	var next_links := _collect_links()
	var geom_same := _links_geometry_equal(_links, next_links)
	if geom_same and _links_equal(_links, next_links):
		return
	_links = next_links
	if not geom_same:
		_passthrough_polygons = VesselLinkGeometry.build_passthrough_polygons(_links, global_position)
		_revision += 1
		links_changed.emit()
	queue_redraw()


func _draw() -> void:
	for link in _links:
		if not link.highlighted:
			_draw_link(link)
	for link in _links:
		if link.highlighted:
			_draw_link(link)


func _flush_dirty() -> void:
	_sync_queued = false
	if not is_inside_tree():
		return
	if _dirty:
		sync_links()


func _collect_links() -> Array[VesselLink]:
	var result: Array[VesselLink] = []
	if _controller == null or _anchors == null:
		return result
	var vessel_windows := _controller.get_visible_windows()
	if vessel_windows.is_empty():
		return result

	var active_panel := _panel_manager.get_active() if _panel_manager != null else null
	var focused_item := Inventory.item_focus_service.current_item_data
	var origin := global_position

	for raw_vessel in vessel_windows:
		var vessel := raw_vessel as SoulVesselData
		if vessel == null:
			continue
		var target_window := vessel_windows[vessel] as SoulVesselWindow
		var highlight := focused_item == vessel or active_panel == target_window
		var link := _build_vessel_link(vessel, target_window, origin, highlight)
		if link == null:
			continue
		result.append(link)
	return result


func _build_vessel_link(
		vessel: SoulVesselData,
		target_window: SoulVesselWindow,
		origin: Vector2,
		highlight: bool
) -> VesselLink:
	if target_window == null or not target_window.is_visible_in_tree():
		return null
	var anchor := _anchors.resolve(vessel, target_window)
	if anchor == null:
		return null
	var link := VesselLinkGeometry.build_link(
			anchor,
			target_window.get_global_rect(),
			target_window.input_ports,
			origin
	)
	if link != null:
		link.vessel = vessel
		link.highlighted = highlight or anchor.is_dragged
	return link


func _draw_link(link: VesselLink) -> void:
	var points := link.curve_points
	if points.size() < 2:
		return

	var line_color := GameTheme.WINDOW_TITLE_BAR
	line_color.a = HIGHLIGHT_ALPHA if link.highlighted else NORMAL_ALPHA
	var outline_color := GameTheme.TEXT_OUTLINE_SOFT
	outline_color.a = HIGHLIGHT_OUTLINE_ALPHA if link.highlighted else NORMAL_OUTLINE_ALPHA

	var width := HIGHLIGHT_WIDTH if link.highlighted else NORMAL_WIDTH
	var dot_radius := HIGHLIGHT_DOT_RADIUS if link.highlighted else NORMAL_DOT_RADIUS

	draw_polyline(points, outline_color, width + OUTLINE_EXTRA, true)
	draw_polyline(points, line_color, width, true)
	draw_circle(link.start, dot_radius + 1.0, outline_color)
	draw_circle(link.start, dot_radius, line_color)
	draw_circle(link.end, dot_radius + 1.0, outline_color)
	draw_circle(link.end, dot_radius, line_color)


func _links_geometry_equal(a: Array[VesselLink], b: Array[VesselLink]) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if not a[i].geometry_equals(b[i]):
			return false
	return true


func _links_equal(a: Array[VesselLink], b: Array[VesselLink]) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		if not a[i].equals(b[i]):
			return false
	return true


func _connect_sources() -> void:
	if _controller != null and not _controller.windows_changed.is_connected(mark_dirty):
		_controller.windows_changed.connect(mark_dirty)
	if _anchors != null and not _anchors.anchors_changed.is_connected(mark_dirty):
		_anchors.anchors_changed.connect(mark_dirty)
	if (
			_panel_manager != null
			and not _panel_manager.active_panel_changed.is_connected(_on_active_panel_changed)
	):
		_panel_manager.active_panel_changed.connect(_on_active_panel_changed)
	if not Inventory.sig_item_focused.is_connected(_on_item_focused):
		Inventory.sig_item_focused.connect(_on_item_focused)
	if not Inventory.sig_item_focus_lost.is_connected(_on_item_focus_lost):
		Inventory.sig_item_focus_lost.connect(_on_item_focus_lost)


func _disconnect_sources() -> void:
	if _controller != null and _controller.windows_changed.is_connected(mark_dirty):
		_controller.windows_changed.disconnect(mark_dirty)
	if _anchors != null and _anchors.anchors_changed.is_connected(mark_dirty):
		_anchors.anchors_changed.disconnect(mark_dirty)
	if _panel_manager != null and is_instance_valid(_panel_manager):
		if _panel_manager.active_panel_changed.is_connected(_on_active_panel_changed):
			_panel_manager.active_panel_changed.disconnect(_on_active_panel_changed)
	if Inventory.sig_item_focused.is_connected(_on_item_focused):
		Inventory.sig_item_focused.disconnect(_on_item_focused)
	if Inventory.sig_item_focus_lost.is_connected(_on_item_focus_lost):
		Inventory.sig_item_focus_lost.disconnect(_on_item_focus_lost)


func _on_active_panel_changed(_panel: BaseWindow) -> void:
	mark_dirty()


func _on_item_focused(_item_data: ItemData, _container_name: String) -> void:
	mark_dirty()


func _on_item_focus_lost(_item_data: ItemData) -> void:
	mark_dirty()
