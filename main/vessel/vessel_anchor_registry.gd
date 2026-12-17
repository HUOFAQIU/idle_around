class_name VesselAnchorRegistry
extends RefCounted

signal anchors_changed

var _host: Control
var _drag_window: ItemWindow
var _window_views: Dictionary = {}


func bind(host: Control, drag_window: ItemWindow = null) -> void:
	unbind()
	_host = host
	_drag_window = drag_window
	if _drag_window != null and is_instance_valid(_drag_window):
		if not _drag_window.item_rect_changed.is_connected(_emit_changed):
			_drag_window.item_rect_changed.connect(_emit_changed)
		if not _drag_window.visibility_changed.is_connected(_emit_changed):
			_drag_window.visibility_changed.connect(_emit_changed)
	if not Inventory.drag_controller.held_changed.is_connected(_on_held_changed):
		Inventory.drag_controller.held_changed.connect(_on_held_changed)
	if not Inventory.drag_controller.drag_ended.is_connected(_emit_changed):
		Inventory.drag_controller.drag_ended.connect(_emit_changed)
	if _host == null:
		return
	if not _host.child_entered_tree.is_connected(_on_host_child_entered):
		_host.child_entered_tree.connect(_on_host_child_entered)
	for child in _host.get_children():
		_register_window(child)


func unbind() -> void:
	_unbind_drag_window()
	if Inventory.drag_controller.held_changed.is_connected(_on_held_changed):
		Inventory.drag_controller.held_changed.disconnect(_on_held_changed)
	if Inventory.drag_controller.drag_ended.is_connected(_emit_changed):
		Inventory.drag_controller.drag_ended.disconnect(_emit_changed)
	if _host != null and is_instance_valid(_host):
		if _host.child_entered_tree.is_connected(_on_host_child_entered):
			_host.child_entered_tree.disconnect(_on_host_child_entered)
	var windows := _window_views.keys()
	for raw_window in windows:
		var window := raw_window as BaseWindow
		_unregister_window(window)
	_window_views.clear()
	_host = null


func _unbind_drag_window() -> void:
	if _drag_window != null and is_instance_valid(_drag_window):
		if _drag_window.item_rect_changed.is_connected(_emit_changed):
			_drag_window.item_rect_changed.disconnect(_emit_changed)
		if _drag_window.visibility_changed.is_connected(_emit_changed):
			_drag_window.visibility_changed.disconnect(_emit_changed)
	_drag_window = null


func resolve(vessel: SoulVesselData, exclude_window: BaseWindow = null) -> Anchor:
	if vessel == null:
		return null
	var dragged := _drag_anchor_for(vessel)
	if dragged != null:
		return dragged

	for raw_window in _window_views:
		var window := raw_window as BaseWindow
		if not is_instance_valid(window) or window.is_queued_for_deletion():
			continue
		if window == exclude_window or window.output_ports == LinkPorts.NONE:
			continue
		if not window.is_visible_in_tree():
			continue
		var found := _anchor_in_window(window, vessel)
		if found != null:
			return found
	return null


func _drag_anchor_for(vessel: SoulVesselData) -> Anchor:
	if (
			_drag_window != null
			and is_instance_valid(_drag_window)
			and _drag_window.is_visible_in_tree()
			and _drag_window.output_ports != LinkPorts.NONE
			and Inventory.drag_controller.moving_item == vessel
	):
		var held := _drag_window.get_held_view()
		if held != null and held.data == vessel:
			var drag_rect := _drag_window.get_global_rect()
			return Anchor.new(drag_rect, drag_rect, _drag_window.output_ports, true)
	return null


func _anchor_in_window(window: BaseWindow, vessel: SoulVesselData) -> Anchor:
	var views: Array[BaseContainerView] = _window_views[window]
	for view in views:
		if view == null or not is_instance_valid(view) or not view.is_visible_in_tree():
			continue
		var item_view := view.find_item_view_by_data(vessel)
		if item_view != null and item_view.is_visible_in_tree():
			return Anchor.new(
					item_view.get_global_rect(), window.get_global_rect(), window.output_ports
			)
	return null


func _on_host_child_entered(node: Node) -> void:
	_register_window(node)


func _register_window(node: Node) -> void:
	if not (node is BaseWindow):
		return
	var window := node as BaseWindow
	if not is_instance_valid(window) or window.is_queued_for_deletion():
		return
	if window.output_ports == LinkPorts.NONE:
		return
	if _window_views.has(window):
		_sync_window_views(window)
		return
	var views: Array[BaseContainerView] = []
	_window_views[window] = views
	_connect_window_signals(window)
	if window.is_node_ready():
		_sync_window_views(window)
	else:
		var ready_cb := _on_window_ready.bind(window)
		if not window.ready.is_connected(ready_cb):
			window.ready.connect(ready_cb, CONNECT_ONE_SHOT)


func _connect_window_signals(window: BaseWindow) -> void:
	var vis_cb := _on_window_visibility_changed.bind(window)
	if not window.visibility_changed.is_connected(vis_cb):
		window.visibility_changed.connect(vis_cb)
	if not window.item_rect_changed.is_connected(_emit_changed):
		window.item_rect_changed.connect(_emit_changed)
	var exit_cb := _on_window_exiting.bind(window)
	if not window.tree_exiting.is_connected(exit_cb):
		window.tree_exiting.connect(exit_cb)


func _unregister_window(window: BaseWindow) -> void:
	if not _window_views.has(window):
		return
	var views: Array[BaseContainerView] = _window_views[window]
	for view in views:
		if view == null or not is_instance_valid(view):
			continue
		if view.items_changed.is_connected(_emit_changed):
			view.items_changed.disconnect(_emit_changed)
		if view.visibility_changed.is_connected(_emit_changed):
			view.visibility_changed.disconnect(_emit_changed)
		if view.item_rect_changed.is_connected(_emit_changed):
			view.item_rect_changed.disconnect(_emit_changed)
	_window_views.erase(window)
	_disconnect_window_signals(window)


func _disconnect_window_signals(window: BaseWindow) -> void:
	if window != null and is_instance_valid(window):
		var vis_cb := _on_window_visibility_changed.bind(window)
		if window.visibility_changed.is_connected(vis_cb):
			window.visibility_changed.disconnect(vis_cb)
		if window.item_rect_changed.is_connected(_emit_changed):
			window.item_rect_changed.disconnect(_emit_changed)
		var exit_cb := _on_window_exiting.bind(window)
		if window.tree_exiting.is_connected(exit_cb):
			window.tree_exiting.disconnect(exit_cb)
		var ready_cb := _on_window_ready.bind(window)
		if window.ready.is_connected(ready_cb):
			window.ready.disconnect(ready_cb)


func _sync_window_views(window: BaseWindow) -> void:
	if window == null or not is_instance_valid(window) or not _window_views.has(window):
		return
	var views: Array[BaseContainerView] = _window_views[window]
	for i in range(views.size() - 1, -1, -1):
		var view := views[i]
		if view == null or not is_instance_valid(view) or view.is_queued_for_deletion():
			views.remove_at(i)
	_collect_container_views(window, views)


func _collect_container_views(node: Node, tracked: Array[BaseContainerView]) -> void:
	if node is BaseContainerView:
		var view := node as BaseContainerView
		if not tracked.has(view):
			tracked.append(view)
			if not view.items_changed.is_connected(_emit_changed):
				view.items_changed.connect(_emit_changed)
			if not view.visibility_changed.is_connected(_emit_changed):
				view.visibility_changed.connect(_emit_changed)
			if not view.item_rect_changed.is_connected(_emit_changed):
				view.item_rect_changed.connect(_emit_changed)
	for child in node.get_children():
		_collect_container_views(child, tracked)


func _on_window_ready(window: BaseWindow) -> void:
	_sync_window_views(window)
	anchors_changed.emit()


func _on_window_visibility_changed(window: BaseWindow) -> void:
	if is_instance_valid(window) and window.is_visible_in_tree():
		_sync_window_views(window)
	anchors_changed.emit()


func _on_window_exiting(window: BaseWindow) -> void:
	_unregister_window(window)
	anchors_changed.emit()


func _on_held_changed(_item: ItemData, _offset: Vector2i, _size: int) -> void:
	anchors_changed.emit()


func _emit_changed() -> void:
	anchors_changed.emit()


class Anchor:
	extends RefCounted

	var item_rect: Rect2
	var bounds_rect: Rect2
	var output_ports: int = LinkPorts.NONE
	var is_dragged: bool = false

	func _init(
			item: Rect2,
			bounds: Rect2,
			ports: int = LinkPorts.NONE,
			dragged: bool = false
	) -> void:
		item_rect = item
		bounds_rect = bounds
		output_ports = ports
		is_dragged = dragged
