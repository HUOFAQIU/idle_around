class_name LinkPorts
extends RefCounted

const NONE: int = 0
const TOP: int = 1
const BOTTOM: int = 2
const LEFT: int = 4
const RIGHT: int = 8
const ALL: int = 15
const ALL_SIDES: Array[int] = [TOP, BOTTOM, LEFT, RIGHT]


static func sides(mask: int) -> Array[int]:
	var result: Array[int] = []
	for side in ALL_SIDES:
		if (mask & side) != 0:
			result.append(side)
	return result


static func normal(side: int) -> Vector2:
	match side:
		TOP:
			return Vector2.UP
		BOTTOM:
			return Vector2.DOWN
		LEFT:
			return Vector2.LEFT
		RIGHT:
			return Vector2.RIGHT
	return Vector2.ZERO


static func edge_point(side: int, bounds: Rect2, focus: Vector2, inset: float = 0.0) -> Vector2:
	match side:
		TOP:
			return Vector2(_clamp_span(focus.x, bounds.position.x, bounds.end.x, inset), bounds.position.y)
		BOTTOM:
			return Vector2(_clamp_span(focus.x, bounds.position.x, bounds.end.x, inset), bounds.end.y)
		LEFT:
			return Vector2(bounds.position.x, _clamp_span(focus.y, bounds.position.y, bounds.end.y, inset))
		RIGHT:
			return Vector2(bounds.end.x, _clamp_span(focus.y, bounds.position.y, bounds.end.y, inset))
	return bounds.get_center()


static func center_point(side: int, bounds: Rect2) -> Vector2:
	return edge_point(side, bounds, bounds.get_center(), 0.0)


static func _clamp_span(value: float, edge_min: float, edge_max: float, inset: float) -> float:
	if inset <= 0.0:
		return clampf(value, edge_min, edge_max)
	if edge_max - edge_min <= inset * 2.0:
		return (edge_min + edge_max) * 0.5
	return clampf(value, edge_min + inset, edge_max - inset)
