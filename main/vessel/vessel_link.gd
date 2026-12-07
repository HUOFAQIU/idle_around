class_name VesselLink
extends RefCounted

var vessel: SoulVesselData
var start: Vector2
var end: Vector2
var start_normal: Vector2
var end_normal: Vector2
var highlighted: bool = false
var cubics: Array[PackedVector2Array] = []
var curve_points: PackedVector2Array


func geometry_equals(other: VesselLink) -> bool:
	if other == null or vessel != other.vessel:
		return false
	if not start.is_equal_approx(other.start) or not end.is_equal_approx(other.end):
		return false
	return start_normal == other.start_normal and end_normal == other.end_normal


func equals(other: VesselLink) -> bool:
	return geometry_equals(other) and highlighted == other.highlighted


func point_at(t: float) -> Vector2:
	if cubics.is_empty():
		return start.lerp(end, clampf(t, 0.0, 1.0))
	return LinkCurve.point_at(cubics, t)
