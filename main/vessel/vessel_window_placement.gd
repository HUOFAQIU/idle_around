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
		anchor: VesselAnchorRegistry.Anchor,
		occupied_rects: Array[Rect2],
		fallback_base: Vector2i
) -> Vector2i:
	if anchor != null:
		var layout := Placement.new()
		layout.area = Rect2(Vector2.ZERO, viewport_size)
		layout.size = win_size
		layout.bounds = anchor.bounds_rect
		layout.occupied = occupied_rects
		var anchor_bounds_rect := anchor.bounds_rect
		var item_center := anchor.item_rect.get_center()

		var below := _try_axis(
				anchor_bounds_rect.end.y + GAP,
				item_center.x - win_size.x * 0.5,
				true,
				layout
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
			var side_pos := _try_axis(fixed_x, item_center.y - win_size.y * 0.5, false, layout)
			if side_pos.x >= 0.0:
				return Vector2i(roundi(side_pos.x), roundi(side_pos.y))

	return _stagger_position(fallback_base, occupied_rects)


static func _try_axis(
		fixed_coord: float,
		ideal_coord: float,
		horizontal: bool,
		layout: Placement
) -> Vector2:
	var area := layout.area
	var win_size := layout.size
	var occupied_rects := layout.occupied
	var along := Vector2.AXIS_X if horizontal else Vector2.AXIS_Y
	var cross := Vector2.AXIS_Y if horizontal else Vector2.AXIS_X
	if fixed_coord < area.position[cross] or fixed_coord > area.end[cross] - win_size[cross]:
		return INVALID_POS

	var span_min := area.position[along]
	var span_max := maxf(span_min, area.end[along] - win_size[along])
	var clamped_ideal := clampf(ideal_coord, span_min, span_max)

	var candidates: Array[float] = [clamped_ideal]
	_append_sibling_candidates(candidates, occupied_rects, fixed_coord, win_size, along)

	var best_dist := INF
	var best_pos := INVALID_POS
	for c in candidates:
		var pos := Vector2(c, fixed_coord) if horizontal else Vector2(fixed_coord, c)
		if not _can_place(Rect2(pos, win_size), area, layout.bounds, occupied_rects):
			continue
		var dist := absf(c - clamped_ideal)
		if dist < best_dist:
			best_dist = dist
			best_pos = pos
	return best_pos


static func _append_sibling_candidates(
		candidates: Array[float],
		occupied_rects: Array[Rect2],
		fixed_coord: float,
		win_size: Vector2,
		along: int
) -> void:
	var cross := 1 - along
	for occ in occupied_rects:
		if occ.position[cross] < fixed_coord + win_size[cross] and occ.end[cross] > fixed_coord:
			candidates.append(occ.end[along] + SIBLING_GAP)
			candidates.append(occ.position[along] - SIBLING_GAP - win_size[along])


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


class Placement:
	var size: Vector2
	var area: Rect2
	var bounds: Rect2
	var occupied: Array[Rect2]
