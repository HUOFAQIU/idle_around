class_name VesselLinkLayer
extends Control

const EDGE_INSET: float = 10.0
const MIN_LINK_DISTANCE: float = 2.0
const CURVE_SEGMENTS: int = 20
const TANGENT_FACTOR: float = 0.42
const TANGENT_MIN: float = 24.0
const TANGENT_MAX: float = 120.0
const NORMAL_WIDTH: float = 2.0
const HIGHLIGHT_WIDTH: float = 3.0
const OUTLINE_EXTRA: float = 2.0
const NORMAL_DOT_RADIUS: float = 3.5
const HIGHLIGHT_DOT_RADIUS: float = 4.5
const NORMAL_ALPHA: float = 0.45
const HIGHLIGHT_ALPHA: float = 0.95
const NORMAL_OUTLINE_ALPHA: float = 0.35
const HIGHLIGHT_OUTLINE_ALPHA: float = 0.75
const PASSTHROUGH_HALF_WIDTH: float = 6.0

var _links: Array[Dictionary] = []
var _passthrough_polygons: Array[PackedVector2Array] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	sync_links()


func get_links() -> Array[Dictionary]:
	return _links


func get_passthrough_polygons() -> Array[PackedVector2Array]:
	sync_links()
	return _passthrough_polygons


func sync_links() -> void:
	var next_links := _collect_links()
	if _links_equal(_links, next_links):
		return
	_links = next_links
	_rebuild_passthrough_polygons()
	queue_redraw()


func _draw() -> void:
	for link in _links:
		if not bool(link["highlighted"]):
			_draw_link(link)
	for link in _links:
		if bool(link["highlighted"]):
			_draw_link(link)


func _collect_links() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var ui := get_parent() as GameUI
	if ui == null:
		return result
	var vessel_windows := ui.get_vessel_windows()
	if vessel_windows.is_empty():
		return result
	var source_views := _collect_source_views(ui)
	if source_views.is_empty():
		return result

	var active_panel := ui.panel_manager.get_active() if ui.panel_manager != null else null
	var focused_item := GBIS.item_focus_service.current_item_data

	for raw_vessel in vessel_windows:
		var vessel := raw_vessel as SoulVesselData
		if vessel == null:
			continue
		var target_window := vessel_windows[vessel] as SoulVesselWindow
		if target_window == null:
			continue
		var match_info := _find_source_item(source_views, vessel)
		if match_info.is_empty():
			continue
		var source_window := match_info["window"] as BaseWindow
		var item_view := match_info["item_view"] as ItemView
		var endpoints := _compute_endpoints(
			item_view.get_global_rect(),
			source_window.get_global_rect(),
			target_window.get_global_rect()
		)
		var start: Vector2 = endpoints["start"]
		var end: Vector2 = endpoints["end"]
		if start.distance_to(end) < MIN_LINK_DISTANCE:
			continue
		var highlighted: bool = (focused_item == vessel) or (active_panel == target_window)
		result.append({
			"vessel": vessel,
			"start": start,
			"end": end,
			"start_normal": endpoints["start_normal"],
			"end_normal": endpoints["end_normal"],
			"highlighted": highlighted,
		})
	return result


func _collect_source_views(ui: GameUI) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for child in ui.get_children():
		if not (child is BaseWindow):
			continue
		if child is SoulVesselWindow:
			continue
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		var window := child as BaseWindow
		if not window.is_visible_in_tree():
			continue
		_append_container_views(window, window, entries)
	return entries


func _append_container_views(node: Node, window: BaseWindow, out: Array[Dictionary]) -> void:
	if node is BaseContainerView:
		var view := node as BaseContainerView
		if view.is_visible_in_tree():
			out.append({"window": window, "view": view})
	for child in node.get_children():
		_append_container_views(child, window, out)


func _find_source_item(source_views: Array[Dictionary], item_data: ItemData) -> Dictionary:
	for entry in source_views:
		var view := entry["view"] as BaseContainerView
		var item_view := view.find_item_view_by_data(item_data)
		if item_view != null and item_view.is_visible_in_tree():
			return {"window": entry["window"], "item_view": item_view}
	return {}


func _compute_endpoints(
	source_item_rect: Rect2,
	source_win_rect: Rect2,
	target_rect: Rect2
) -> Dictionary:
	var source_center := source_item_rect.get_center()
	var target_center := target_rect.get_center()
	var h_gap := maxf(target_rect.position.x - source_win_rect.end.x, source_win_rect.position.x - target_rect.end.x)
	var v_gap := maxf(target_rect.position.y - source_win_rect.end.y, source_win_rect.position.y - target_rect.end.y)
	var dx := target_center.x - source_center.x
	var dy := target_center.y - source_center.y
	var use_horizontal := (h_gap >= v_gap) if (h_gap > 0.0 or v_gap > 0.0) else (absf(dx) >= absf(dy))

	var start: Vector2
	var end: Vector2
	var start_normal: Vector2
	var end_normal: Vector2
	if use_horizontal:
		var start_y := _clamp_edge(source_center.y, source_win_rect.position.y, source_win_rect.end.y)
		var end_y := _clamp_edge(target_center.y, target_rect.position.y, target_rect.end.y)
		if dx >= 0.0:
			start = Vector2(source_win_rect.end.x, start_y)
			end = Vector2(target_rect.position.x, end_y)
			start_normal = Vector2.RIGHT
			end_normal = Vector2.LEFT
		else:
			start = Vector2(source_win_rect.position.x, start_y)
			end = Vector2(target_rect.end.x, end_y)
			start_normal = Vector2.LEFT
			end_normal = Vector2.RIGHT
	else:
		var start_x := _clamp_edge(source_center.x, source_win_rect.position.x, source_win_rect.end.x)
		var end_x := _clamp_edge(target_center.x, target_rect.position.x, target_rect.end.x)
		if dy >= 0.0:
			start = Vector2(start_x, source_win_rect.end.y)
			end = Vector2(end_x, target_rect.position.y)
			start_normal = Vector2.DOWN
			end_normal = Vector2.UP
		else:
			start = Vector2(start_x, source_win_rect.position.y)
			end = Vector2(end_x, target_rect.end.y)
			start_normal = Vector2.UP
			end_normal = Vector2.DOWN

	return {
		"start": start - global_position,
		"end": end - global_position,
		"start_normal": start_normal,
		"end_normal": end_normal,
	}


func _clamp_edge(value: float, edge_min: float, edge_max: float) -> float:
	if edge_max - edge_min <= EDGE_INSET * 2.0:
		return (edge_min + edge_max) * 0.5
	return clampf(value, edge_min + EDGE_INSET, edge_max - EDGE_INSET)


func _sample_curve(link: Dictionary) -> PackedVector2Array:
	var start: Vector2 = link["start"]
	var end: Vector2 = link["end"]
	var start_normal: Vector2 = link["start_normal"]
	var end_normal: Vector2 = link["end_normal"]

	var tangent := clampf(start.distance_to(end) * TANGENT_FACTOR, TANGENT_MIN, TANGENT_MAX)
	var p1 := start + start_normal * tangent
	var p2 := end + end_normal * tangent

	var points := PackedVector2Array()
	points.resize(CURVE_SEGMENTS + 1)
	for i in range(CURVE_SEGMENTS + 1):
		var t := float(i) / float(CURVE_SEGMENTS)
		points[i] = start.bezier_interpolate(p1, p2, end, t)
	return points


func _rebuild_passthrough_polygons() -> void:
	_passthrough_polygons.clear()
	var origin := global_position
	for link in _links:
		var local_points := _sample_curve(link)
		var global_points := PackedVector2Array()
		global_points.resize(local_points.size())
		for i in range(local_points.size()):
			global_points[i] = local_points[i] + origin
		var ribbons := Geometry2D.offset_polyline(
			global_points,
			PASSTHROUGH_HALF_WIDTH,
			Geometry2D.JOIN_ROUND,
			Geometry2D.END_ROUND
		)
		for poly in ribbons:
			if poly.size() >= 3:
				_passthrough_polygons.append(poly)


func _draw_link(link: Dictionary) -> void:
	var start: Vector2 = link["start"]
	var end: Vector2 = link["end"]
	var highlighted := bool(link["highlighted"])
	var points := _sample_curve(link)

	var line_color := GameColors.to_color(GameColors.WINDOW_TITLE_BAR)
	line_color.a = HIGHLIGHT_ALPHA if highlighted else NORMAL_ALPHA
	var outline_color := GameColors.to_color(GameColors.TEXT_OUTLINE_SOFT)
	outline_color.a = HIGHLIGHT_OUTLINE_ALPHA if highlighted else NORMAL_OUTLINE_ALPHA

	var width := HIGHLIGHT_WIDTH if highlighted else NORMAL_WIDTH
	var dot_radius := HIGHLIGHT_DOT_RADIUS if highlighted else NORMAL_DOT_RADIUS

	draw_polyline(points, outline_color, width + OUTLINE_EXTRA, true)
	draw_polyline(points, line_color, width, true)
	draw_circle(start, dot_radius + 1.0, outline_color)
	draw_circle(start, dot_radius, line_color)
	draw_circle(end, dot_radius + 1.0, outline_color)
	draw_circle(end, dot_radius, line_color)


func _links_equal(a: Array[Dictionary], b: Array[Dictionary]) -> bool:
	if a.size() != b.size():
		return false
	for i in range(a.size()):
		var la := a[i]
		var lb := b[i]
		if la["vessel"] != lb["vessel"]:
			return false
		if bool(la["highlighted"]) != bool(lb["highlighted"]):
			return false
		if not (la["start"] as Vector2).is_equal_approx(lb["start"] as Vector2):
			return false
		if not (la["end"] as Vector2).is_equal_approx(lb["end"] as Vector2):
			return false
		if la["start_normal"] != lb["start_normal"] or la["end_normal"] != lb["end_normal"]:
			return false
	return true
