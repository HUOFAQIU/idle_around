class_name VesselLinkGeometry
extends RefCounted

const EDGE_INSET: float = 10.0
const PORT_DISTANCE_EPSILON: float = 1.0
const MIN_LINK_DISTANCE: float = 2.0
const CURVE_SEGMENTS: int = 56
const PASSTHROUGH_SEGMENTS: int = 16
const PASSTHROUGH_MIN_VERTEX_DIST: float = 2.0
const PASSTHROUGH_HALF_WIDTH: float = 6.0


static func build_link(
		source: VesselAnchorRegistry.Anchor,
		target_rect: Rect2,
		target_input_ports: int,
		layer_origin: Vector2 = Vector2.ZERO
) -> VesselLink:
	var source_item_rect := source.item_rect
	var source_win_rect := source.bounds_rect
	var out_ports := LinkPorts.sides(source.output_ports)
	var in_ports := LinkPorts.sides(target_input_ports)
	if out_ports.is_empty() or in_ports.is_empty():
		return null

	var min_port_dist := INF
	var port_distances: Array[float] = []
	for out_port in out_ports:
		var dist := _port_item_distance(out_port, source_win_rect, source_item_rect)
		port_distances.append(dist)
		min_port_dist = minf(min_port_dist, dist)
	var nearest_out_ports: Array[int] = []
	for i in range(out_ports.size()):
		if port_distances[i] <= min_port_dist + PORT_DISTANCE_EPSILON:
			nearest_out_ports.append(out_ports[i])

	var item_center := source_item_rect.get_center()
	var best_cost := INF
	var best_start := Vector2.ZERO
	var best_end := Vector2.ZERO
	var best_start_normal := Vector2.ZERO
	var best_end_normal := Vector2.ZERO
	var best_cubics: Array[PackedVector2Array] = []

	for out_port in nearest_out_ports:
		var cand_start := (
				LinkPorts.edge_point(out_port, source_win_rect, item_center, EDGE_INSET) - layer_origin
		)
		var cand_start_normal := LinkPorts.normal(out_port)
		for in_port in in_ports:
			var cand_end := LinkPorts.center_point(in_port, target_rect) - layer_origin
			var cand_end_normal := LinkPorts.normal(in_port)
			var cand_cubics := LinkCurve.route(
					cand_start, cand_end, cand_start_normal, cand_end_normal
			)
			var cost := LinkCurve.control_length(cand_cubics)
			if cost < best_cost:
				best_cost = cost
				best_start = cand_start
				best_end = cand_end
				best_start_normal = cand_start_normal
				best_end_normal = cand_end_normal
				best_cubics = cand_cubics

	if best_start.distance_to(best_end) < MIN_LINK_DISTANCE:
		return null

	var link := VesselLink.new()
	link.start = best_start
	link.end = best_end
	link.start_normal = best_start_normal
	link.end_normal = best_end_normal
	link.cubics = best_cubics
	link.curve_points = LinkCurve.sample(best_cubics, CURVE_SEGMENTS)
	return link


static func build_passthrough_polygons(
		links: Array[VesselLink],
		layer_origin: Vector2,
		half_width: float = PASSTHROUGH_HALF_WIDTH
) -> Array[PackedVector2Array]:
	var polygons: Array[PackedVector2Array] = []
	for link in links:
		var coarse_points := LinkCurve.sample(link.cubics, PASSTHROUGH_SEGMENTS)
		if coarse_points.size() < 2:
			continue
		var global_points := PackedVector2Array()
		global_points.resize(coarse_points.size())
		for i in range(coarse_points.size()):
			global_points[i] = coarse_points[i] + layer_origin
		var ribbons := Geometry2D.offset_polyline(
				global_points,
				half_width,
				Geometry2D.JOIN_SQUARE,
				Geometry2D.END_SQUARE
		)
		for poly in ribbons:
			var simplified := _simplify_polygon(poly, PASSTHROUGH_MIN_VERTEX_DIST)
			if simplified.size() >= 3:
				polygons.append(simplified)
	return polygons


static func _port_item_distance(side: int, win_rect: Rect2, item_rect: Rect2) -> float:
	match side:
		LinkPorts.TOP:
			return maxf(item_rect.position.y - win_rect.position.y, 0.0)
		LinkPorts.BOTTOM:
			return maxf(win_rect.end.y - item_rect.end.y, 0.0)
		LinkPorts.LEFT:
			return maxf(item_rect.position.x - win_rect.position.x, 0.0)
		LinkPorts.RIGHT:
			return maxf(win_rect.end.x - item_rect.end.x, 0.0)
	return INF


static func _simplify_polygon(poly: PackedVector2Array, min_dist: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var min_sq := min_dist * min_dist
	for p in poly:
		var rp := p.round()
		if out.is_empty() or out[out.size() - 1].distance_squared_to(rp) >= min_sq:
			out.append(rp)
	while out.size() >= 2 and out[0].distance_squared_to(out[out.size() - 1]) < min_sq:
		out.remove_at(out.size() - 1)
	return out
