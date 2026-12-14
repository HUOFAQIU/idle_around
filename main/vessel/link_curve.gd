class_name LinkCurve
extends RefCounted

const TANGENT_FACTOR: float = 0.42
const TANGENT_MIN: float = 24.0
const TANGENT_MAX: float = 120.0
const LOOP_SPLIT_THRESHOLD: float = 80.0
const ORTHO_SPLIT_THRESHOLD: float = 140.0
const LOOP_SIDE_CLEARANCE: float = 120.0
const LOOP_TANGENT_MIN: float = 40.0
const LOOP_TANGENT_MAX: float = 96.0
const LOOP_ARCH_FACTOR: float = 0.65
const LOOP_MID_OVERSHOOT: float = 0.35
const LOOP_RAMP_MIN: float = 24.0
const LOOP_RAMP_FACTOR: float = 0.65


static func route(
		start: Vector2,
		end: Vector2,
		start_normal: Vector2,
		end_normal: Vector2
) -> Array[PackedVector2Array]:
	var single := _single_cubic(start, end, start_normal, end_normal)
	var delta := end - start

	if start_normal.dot(end_normal) < -0.5:
		var back := -delta.dot(start_normal)
		if back <= 0.0:
			return [single]
		var side := Vector2(-start_normal.y, start_normal.x)
		var lat := delta.dot(side)
		var mid := (start + end) * 0.5
		if absf(lat) < LOOP_SPLIT_THRESHOLD:
			var side_sign := 1.0 if lat >= 0.0 else -1.0
			var start_lat := start.dot(side) * side_sign
			var end_lat := end.dot(side) * side_sign
			var outer_lat := maxf(start_lat, end_lat) + LOOP_SIDE_CLEARANCE
			mid = start_normal * mid.dot(start_normal) + side * (outer_lat * side_sign)
		var ramp := maxf(LOOP_RAMP_MIN, absf(lat) * LOOP_RAMP_FACTOR)
		return _build_loop_or_blend(
				single,
				start,
				end,
				start_normal,
				end_normal,
				mid,
				-start_normal,
				side,
				back,
				ramp,
				LOOP_MID_OVERSHOOT
		)

	if absf(start_normal.dot(end_normal)) < 0.5:
		return _route_orthogonal(single, start, end, start_normal, end_normal)

	return [single]


static func control_length(cubics: Array[PackedVector2Array]) -> float:
	var total: float = 0.0
	for cubic in cubics:
		total += (
				cubic[0].distance_to(cubic[1])
				+ cubic[1].distance_to(cubic[2])
				+ cubic[2].distance_to(cubic[3])
		)
	return total


static func sample(cubics: Array[PackedVector2Array], segments: int) -> PackedVector2Array:
	if cubics.is_empty():
		return PackedVector2Array()
	var per_cubic := maxi(ceili(float(maxi(segments, 1)) / float(cubics.size())), 1)
	var points := PackedVector2Array()
	for c_idx in range(cubics.size()):
		var cubic := cubics[c_idx]
		var start_i := 0 if c_idx == 0 else 1
		for i in range(start_i, per_cubic + 1):
			var t := float(i) / float(per_cubic)
			points.append(cubic[0].bezier_interpolate(cubic[1], cubic[2], cubic[3], t))
	return points


static func point_at(cubics: Array[PackedVector2Array], t: float) -> Vector2:
	if cubics.is_empty():
		return Vector2.ZERO
	var scaled := clampf(t, 0.0, 1.0) * float(cubics.size())
	var idx := mini(int(floorf(scaled)), cubics.size() - 1)
	var local_t := clampf(scaled - float(idx), 0.0, 1.0)
	var cubic := cubics[idx]
	return cubic[0].bezier_interpolate(cubic[1], cubic[2], cubic[3], local_t)


static func _route_orthogonal(
		single: PackedVector2Array,
		start: Vector2,
		end: Vector2,
		start_normal: Vector2,
		end_normal: Vector2
) -> Array[PackedVector2Array]:
	var delta := end - start
	var out_proj := delta.dot(start_normal)
	var in_proj := delta.dot(end_normal)
	var back_in := maxf(in_proj, 0.0)
	var back_out := maxf(-out_proj, 0.0)
	if back_in <= 0.0 and back_out <= 0.0:
		return [single]

	var loop_in: Array[PackedVector2Array] = []
	var loop_out: Array[PackedVector2Array] = []
	if back_in > 0.0:
		var start_out := start.dot(start_normal)
		var end_out := end.dot(start_normal)
		var mid_out := (
				(start_out + end_out) * 0.5
				if out_proj >= ORTHO_SPLIT_THRESHOLD
				else maxf(start_out, end_out) + LOOP_SIDE_CLEARANCE
		)
		var mid_in := (start.dot(end_normal) + end.dot(end_normal)) * 0.5
		var mid := start_normal * mid_out + end_normal * mid_in
		loop_in = _build_loop_cubics(
				start, end, start_normal, end_normal, mid, end_normal, start_normal, 0.0
		)
	if back_out > 0.0:
		var start_in := start.dot(end_normal)
		var end_in := end.dot(end_normal)
		var mid_in := (
				(start_in + end_in) * 0.5
				if -in_proj >= ORTHO_SPLIT_THRESHOLD
				else maxf(start_in, end_in) + LOOP_SIDE_CLEARANCE
		)
		var mid_out := (start.dot(start_normal) + end.dot(start_normal)) * 0.5
		var mid := start_normal * mid_out + end_normal * mid_in
		loop_out = _build_loop_cubics(
				start, end, start_normal, end_normal, mid, -start_normal, end_normal, 0.0
		)

	var loop: Array[PackedVector2Array]
	var weight: float
	if back_in > 0.0 and back_out > 0.0:
		var w_out := smoothstep(0.0, 1.0, back_out / (back_in + back_out))
		loop = _blend_cubics(loop_in, loop_out, w_out)
		weight = maxf(
				smoothstep(0.0, LOOP_RAMP_MIN, back_in),
				smoothstep(0.0, LOOP_RAMP_MIN, back_out)
		)
	elif back_in > 0.0:
		var ramp := maxf(LOOP_RAMP_MIN, maxf(out_proj, 0.0) * LOOP_RAMP_FACTOR)
		loop = loop_in
		weight = smoothstep(0.0, ramp, back_in)
	else:
		var ramp := maxf(LOOP_RAMP_MIN, maxf(-in_proj, 0.0) * LOOP_RAMP_FACTOR)
		loop = loop_out
		weight = smoothstep(0.0, ramp, back_out)
	if weight >= 1.0:
		return loop
	return _blend_cubics(_split_single_cubic(single), loop, weight)


static func _build_loop_or_blend(
		single: PackedVector2Array,
		start: Vector2,
		end: Vector2,
		start_normal: Vector2,
		end_normal: Vector2,
		mid: Vector2,
		mid_dir: Vector2,
		lateral_axis: Vector2,
		back: float,
		ramp: float,
		mid_overshoot: float
) -> Array[PackedVector2Array]:
	var loop_cubics := _build_loop_cubics(
			start, end, start_normal, end_normal, mid, mid_dir, lateral_axis, mid_overshoot
	)
	var weight := smoothstep(0.0, ramp, back)
	if weight >= 1.0:
		return loop_cubics
	return _blend_cubics(_split_single_cubic(single), loop_cubics, weight)


static func _build_loop_cubics(
		start: Vector2,
		end: Vector2,
		start_normal: Vector2,
		end_normal: Vector2,
		mid: Vector2,
		mid_dir: Vector2,
		lateral_axis: Vector2,
		mid_overshoot: float
) -> Array[PackedVector2Array]:
	var span_along := maxf((end - start).dot(mid_dir) * 0.5, 0.0)
	var lat1 := absf((mid - start).dot(lateral_axis))
	var lat2 := absf((end - mid).dot(lateral_axis))
	var h_start := clampf(lat1 * LOOP_ARCH_FACTOR, LOOP_TANGENT_MIN, LOOP_TANGENT_MAX)
	var h_end := clampf(lat2 * LOOP_ARCH_FACTOR, LOOP_TANGENT_MIN, LOOP_TANGENT_MAX)
	var min_end := minf(h_start, h_end)
	var h_mid := maxf(span_along + min_end * mid_overshoot, min_end)
	return _split_cubics(
			start, end, start_normal, end_normal, mid, mid_dir, h_start, h_mid, h_end
	)


static func _single_cubic(
		start: Vector2,
		end: Vector2,
		start_normal: Vector2,
		end_normal: Vector2
) -> PackedVector2Array:
	var tangent := clampf(start.distance_to(end) * TANGENT_FACTOR, TANGENT_MIN, TANGENT_MAX)
	return PackedVector2Array([
		start,
		start + start_normal * tangent,
		end + end_normal * tangent,
		end,
	])


static func _split_single_cubic(cubic: PackedVector2Array) -> Array[PackedVector2Array]:
	var p0 := cubic[0]
	var p1 := cubic[1]
	var p2 := cubic[2]
	var p3 := cubic[3]
	var q0 := p0.lerp(p1, 0.5)
	var q1 := p1.lerp(p2, 0.5)
	var q2 := p2.lerp(p3, 0.5)
	var r0 := q0.lerp(q1, 0.5)
	var r1 := q1.lerp(q2, 0.5)
	var mid := r0.lerp(r1, 0.5)
	return [
		PackedVector2Array([p0, q0, r0, mid]),
		PackedVector2Array([mid, r1, q2, p3]),
	]


static func _blend_cubics(
		a: Array[PackedVector2Array],
		b: Array[PackedVector2Array],
		weight: float
) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	for idx in range(a.size()):
		var ca := a[idx]
		var cb := b[idx]
		result.append(PackedVector2Array([
			ca[0].lerp(cb[0], weight),
			ca[1].lerp(cb[1], weight),
			ca[2].lerp(cb[2], weight),
			ca[3].lerp(cb[3], weight),
		]))
	return result


static func _split_cubics(
		start: Vector2,
		end: Vector2,
		start_normal: Vector2,
		end_normal: Vector2,
		mid: Vector2,
		mid_dir: Vector2,
		h_start: float,
		h_mid: float,
		h_end: float
) -> Array[PackedVector2Array]:
	return [
		PackedVector2Array([
			start,
			start + start_normal * h_start,
			mid - mid_dir * h_mid,
			mid,
		]),
		PackedVector2Array([
			mid,
			mid + mid_dir * h_mid,
			end + end_normal * h_end,
			end,
		]),
	]
