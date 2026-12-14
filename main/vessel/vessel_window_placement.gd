class_name VesselWindowPlacement
extends RefCounted

const GAP: float = 44.0
const SIBLING_GAP: float = 12.0
const STAGGER_OFFSET := Vector2i(28, 28)
const NEAR_THRESHOLD: float = 16.0
const STAGGER_LIMIT: int = 12
const INVALID_POS := Vector2(-1.0, -1.0)


static func pick_position(
		win_size: Vector2,
		viewport_size: Vector2,
		anchor_item_rect: Rect2,
		anchor_bounds_rect: Rect2,
		has_anchor: bool,
		occupied_rects: Array[Rect2],
		fallback_base: Vector2i
) -> Vector2i:
	if has_anchor:
		var area := Rect2(Vector2.ZERO, viewport_size)
		var item_center := anchor_item_rect.get_center()

		var below := _try_axis(
				anchor_bounds_rect.end.y + GAP,
				item_center.x - win_size.x * 0.5,
				true,
				win_size,
				area,
				anchor_bounds_rect,
				occupied_rects
		)
		if below.x >= 0.0:
			return Vector2i(roundi(below.x), roundi(below.y))

		var side_order := (
				[LinkPorts.LEFT, LinkPorts.RIGHT]
				if item_center.x <= anchor_bounds_rect.get_center().x
				else [LinkPorts.RIGHT, LinkPorts.LEFT]
		)
		for side in side_order:
			var fixed_x := (
					anchor_bounds_rect.position.x - GAP - win_size.x
					if side == LinkPorts.LEFT
					else anchor_bounds_rect.end.x + GAP
			)
			var side_pos := _try_axis(
					fixed_x,
					item_center.y - win_size.y * 0.5,
					false,
					win_size,
					area,
					anchor_bounds_rect,
					occupied_rects
			)
			if side_pos.x >= 0.0:
				return Vector2i(roundi(side_pos.x), roundi(side_pos.y))

	return _stagger_position(fallback_base, occupied_rects)


static func _try_axis(
		fixed_coord: float,
		ideal_coord: float,
		horizontal: bool,
		win_size: Vector2,
		area: Rect2,
		anchor_bounds: Rect2,
		occupied_rects: Array[Rect2]
) -> Vector2:
	var fixed_min := area.position.y if horizontal else area.position.x
	var fixed_limit := (area.end.y - win_size.y) if horizontal else (area.end.x - win_size.x)
	if fixed_coord < fixed_min or fixed_coord > fixed_limit:
		return INVALID_POS

	var span_min := area.position.x if horizontal else area.position.y
	var span_max := maxf(
			span_min,
			(area.end.x - win_size.x) if horizontal else (area.end.y - win_size.y)
	)
	var clamped_ideal := clampf(ideal_coord, span_min, span_max)
	var size_along := win_size.x if horizontal else win_size.y
	var size_cross := win_size.y if horizontal else win_size.x

	var candidates: Array[float] = [clamped_ideal]
	for occ in occupied_rects:
		var occ_cross_min := occ.position.y if horizontal else occ.position.x
		var occ_cross_max := occ.end.y if horizontal else occ.end.x
		if occ_cross_min < fixed_coord + size_cross and occ_cross_max > fixed_coord:
			var occ_along_min := occ.position.x if horizontal else occ.position.y
			var occ_along_max := occ.end.x if horizontal else occ.end.y
			candidates.append(occ_along_max + SIBLING_GAP)
			candidates.append(occ_along_min - SIBLING_GAP - size_along)

	var best_dist := INF
	var best_pos := INVALID_POS
	for c in candidates:
		var pos := Vector2(c, fixed_coord) if horizontal else Vector2(fixed_coord, c)
		if not _can_place(Rect2(pos, win_size), area, anchor_bounds, occupied_rects):
			continue
		var dist := absf(c - clamped_ideal)
		if dist < best_dist:
			best_dist = dist
			best_pos = pos
	return best_pos


static func _can_place(
		rect: Rect2,
		area: Rect2,
		anchor_bounds: Rect2,
		occupied_rects: Array[Rect2]
) -> bool:
	if (
			rect.position.x < area.position.x
			or rect.position.y < area.position.y
			or rect.end.x > area.end.x
			or rect.end.y > area.end.y
	):
		return false
	if rect.intersects(anchor_bounds):
		return false
	for occ in occupied_rects:
		if rect.intersects(occ):
			return false
	return true


static func _stagger_position(base_pos: Vector2i, occupied_rects: Array[Rect2]) -> Vector2i:
	var candidate := base_pos
	for _step in range(STAGGER_LIMIT):
		if not _has_rect_near(candidate, occupied_rects):
			return candidate
		candidate += STAGGER_OFFSET
	return base_pos


static func _has_rect_near(target: Vector2i, occupied_rects: Array[Rect2]) -> bool:
	for occ in occupied_rects:
		if (
				absf(occ.position.x - float(target.x)) < NEAR_THRESHOLD
				and absf(occ.position.y - float(target.y)) < NEAR_THRESHOLD
		):
			return true
	return false
