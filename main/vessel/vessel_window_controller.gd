class_name VesselWindowController
extends RefCounted

signal windows_changed

const VESSEL_WINDOW_SCENE_PATH := "res://windows/Vessel/vessel_window.tscn"

var _host: Control
var _panel_manager: PanelManager
var _anchors: VesselAnchorRegistry
var _windows: Dictionary[SoulVesselData, SoulVesselWindow] = {}


func bind(
		host: Control,
		panel_manager: PanelManager,
		anchors: VesselAnchorRegistry = null
) -> void:
	unbind()
	_host = host
	_panel_manager = panel_manager
	_anchors = anchors
	if not Inventory.sig_item_activated.is_connected(_on_item_activated):
		Inventory.sig_item_activated.connect(_on_item_activated)
	if not Inventory.sig_item_disposed.is_connected(_on_item_disposed):
		Inventory.sig_item_disposed.connect(_on_item_disposed)


func unbind() -> void:
	if Inventory.sig_item_activated.is_connected(_on_item_activated):
		Inventory.sig_item_activated.disconnect(_on_item_activated)
	if Inventory.sig_item_disposed.is_connected(_on_item_disposed):
		Inventory.sig_item_disposed.disconnect(_on_item_disposed)
	for vessel in _windows.keys():
		_detach_window(vessel, _windows[vessel])
	_windows.clear()
	_host = null
	_panel_manager = null
	_anchors = null


func get_window(vessel: SoulVesselData) -> SoulVesselWindow:
	var existing := _windows.get(vessel) as SoulVesselWindow
	if existing != null and is_instance_valid(existing) and not existing.is_queued_for_deletion():
		return existing
	return null


func is_open(vessel: SoulVesselData) -> bool:
	var existing := get_window(vessel)
	return existing != null and existing.visible


func open_all(vessels: Array[SoulVesselData]) -> void:
	for vessel in vessels:
		if not is_open(vessel):
			open(vessel)


func close_all(vessels: Array[SoulVesselData]) -> void:
	for vessel in vessels:
		if is_open(vessel):
			close(vessel)


func get_visible_windows() -> Dictionary:
	var result: Dictionary = {}
	for vessel in _windows:
		var window := _windows[vessel]
		if (
				window != null
				and is_instance_valid(window)
				and not window.is_queued_for_deletion()
				and window.visible
		):
			result[vessel] = window
	return result


func open(vessel: SoulVesselData) -> SoulVesselWindow:
	if vessel == null or _host == null or _panel_manager == null:
		return null
	var existing := get_window(vessel)
	if existing != null:
		existing.bind_vessel(vessel)
		if existing.visible:
			_panel_manager.raise(existing)
		else:
			_panel_manager.open(existing)
		windows_changed.emit()
		return existing

	var packed := _load_scene(VESSEL_WINDOW_SCENE_PATH)
	var window := packed.instantiate() as SoulVesselWindow if packed != null else null
	if window == null:
		return null
	var fallback_base := window.open_position
	window.name = "VesselWindow_%d" % vessel.get_instance_id()
	window.destroy_on_close = true
	window.visible = false
	_attach_window(vessel, window)
	_host.add_child(window)
	window.bind_vessel(vessel)
	window.open_position = _resolve_open_position(vessel, window, fallback_base)
	_windows[vessel] = window
	_panel_manager.open(window)
	windows_changed.emit()
	return window


func close(vessel: SoulVesselData) -> void:
	var existing := get_window(vessel)
	if existing != null:
		existing.request_close()


func _resolve_open_position(
		vessel: SoulVesselData,
		window: SoulVesselWindow,
		fallback_base: Vector2i
) -> Vector2i:
	var origin := _host.global_position
	var anchor := _anchors.resolve(vessel) if _anchors != null else null
	var local_anchor: VesselAnchorRegistry.Anchor
	if anchor != null:
		local_anchor = VesselAnchorRegistry.Anchor.new(
				Rect2(anchor.item_rect.position - origin, anchor.item_rect.size),
				Rect2(anchor.bounds_rect.position - origin, anchor.bounds_rect.size)
		)

	var occupied := _occupied_window_rects()

	var viewport_size := Vector2(1600.0, 960.0)
	var viewport := _host.get_viewport()
	if viewport != null:
		var visible_size := viewport.get_visible_rect().size
		if visible_size.x > 1.0 and visible_size.y > 1.0:
			viewport_size = visible_size

	return VesselWindowPlacement.pick_position(
			window.expected_size(),
			viewport_size,
			local_anchor,
			occupied,
			fallback_base
	)


func _occupied_window_rects() -> Array[Rect2]:
	var occupied: Array[Rect2] = []
	for other in _windows.values():
		if other == null or not is_instance_valid(other) or other.is_queued_for_deletion():
			continue
		if not other.visible:
			continue
		occupied.append(Rect2(other.position, other.size))
	return occupied


func _attach_window(vessel: SoulVesselData, window: SoulVesselWindow) -> void:
	var close_cb := _on_window_closed.bind(vessel, window)
	if not window.close_requested.is_connected(close_cb):
		window.close_requested.connect(close_cb)
	if not window.tree_exiting.is_connected(close_cb):
		window.tree_exiting.connect(close_cb)
	if not window.item_rect_changed.is_connected(_emit_changed):
		window.item_rect_changed.connect(_emit_changed)
	if not window.visibility_changed.is_connected(_emit_changed):
		window.visibility_changed.connect(_emit_changed)


func _detach_window(vessel: SoulVesselData, window: SoulVesselWindow) -> void:
	if window == null or not is_instance_valid(window):
		return
	var close_cb := _on_window_closed.bind(vessel, window)
	if window.close_requested.is_connected(close_cb):
		window.close_requested.disconnect(close_cb)
	if window.tree_exiting.is_connected(close_cb):
		window.tree_exiting.disconnect(close_cb)
	if window.item_rect_changed.is_connected(_emit_changed):
		window.item_rect_changed.disconnect(_emit_changed)
	if window.visibility_changed.is_connected(_emit_changed):
		window.visibility_changed.disconnect(_emit_changed)


func _on_item_activated(item_data: ItemData) -> void:
	if item_data is SoulVesselData:
		open(item_data as SoulVesselData)


func _on_item_disposed(item_data: ItemData) -> void:
	if item_data is SoulVesselData:
		close(item_data as SoulVesselData)


func _on_window_closed(vessel: SoulVesselData, window: SoulVesselWindow) -> void:
	if _windows.get(vessel) != window:
		return
	_detach_window(vessel, window)
	_windows.erase(vessel)
	windows_changed.emit()


func _emit_changed() -> void:
	windows_changed.emit()


func _load_scene(path: String) -> PackedScene:
	var status := ResourceLoader.load_threaded_get_status(path)
	if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return ResourceLoader.load_threaded_get(path) as PackedScene
	return load(path) as PackedScene
