class_name UnitSpatialIndex extends RefCounted

const BUCKET_PX: float = 36.0
const LARGE_RADIUS_THRESHOLD: float = 12.0
const SOFT_RADIUS_RATIO: float = 1.0
const PBD_COMPLIANCE: float = 0.45
const MASS_RATIO_THRESHOLD: float = 1.15
const SMALL_ON_BIG_PUSH: float = 0.0
const MASS_PUSH_MAX: float = 4.0
const TANGENT_PART_STRENGTH: float = 1.45
const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(0, 0),
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(1, -1),
	Vector2i(-1, -1),
]

var _buckets: Dictionary = {}
var _bucket_of_unit: Dictionary = {}
var _large_units: Array[BattleUnit] = []
var _max_radius: float = 12.0


func register(unit: BattleUnit) -> void:
	var key := _bucket_key(unit.position)
	var bucket: Array = _buckets.get(key, [])
	bucket.append(unit)
	_buckets[key] = bucket
	_bucket_of_unit[unit.get_instance_id()] = key
	if unit.body_radius >= LARGE_RADIUS_THRESHOLD and not _large_units.has(unit):
		_large_units.append(unit)
	if unit.body_radius > _max_radius:
		_max_radius = unit.body_radius


func unregister(unit: BattleUnit) -> void:
	var id := unit.get_instance_id()
	if not _bucket_of_unit.has(id):
		return
	var key: Vector2i = _bucket_of_unit[id]
	_bucket_of_unit.erase(id)
	var bucket: Array = _buckets.get(key, [])
	bucket.erase(unit)
	if bucket.is_empty():
		_buckets.erase(key)
	else:
		_buckets[key] = bucket
	var large_idx := _large_units.find(unit)
	if large_idx >= 0:
		_large_units.remove_at(large_idx)
		_recompute_max_radius()


func update(unit: BattleUnit) -> void:
	var id := unit.get_instance_id()
	var new_key := _bucket_key(unit.position)
	if _bucket_of_unit.get(id) == new_key:
		return
	var old_key: Vector2i = _bucket_of_unit.get(id, new_key)
	var old_bucket: Array = _buckets.get(old_key, [])
	old_bucket.erase(unit)
	if old_bucket.is_empty():
		_buckets.erase(old_key)
	else:
		_buckets[old_key] = old_bucket
	var new_bucket: Array = _buckets.get(new_key, [])
	new_bucket.append(unit)
	_buckets[new_key] = new_bucket
	_bucket_of_unit[id] = new_key


func near(pos: Vector2, radius: float) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	var key_radius := int(ceil(radius / BUCKET_PX))
	var center := _bucket_key(pos)
	for bx in range(center.x - key_radius, center.x + key_radius + 1):
		for by in range(center.y - key_radius, center.y + key_radius + 1):
			var bucket = _buckets.get(Vector2i(bx, by))
			if bucket == null:
				continue
			for unit in bucket:
				if unit != null and not unit.is_dead and pos.distance_to(unit.position) <= radius:
					result.append(unit)
	return result


func find_clear_spawn_pos(
	origin: Vector2,
	min_dist: float,
	max_dist: float,
	unit_radius: float,
	rng: RandomNumberGenerator,
	samples: int = 4
) -> Vector2:
	var best_pos := origin + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(min_dist, max_dist)
	var best_overlap := INF
	var check_r := maxf(unit_radius * 2.2, 16.0)
	for _i in range(maxi(samples, 1)):
		var r := rng.randf_range(min_dist, max_dist)
		var cand := origin + Vector2.from_angle(rng.randf() * TAU) * r
		var overlap := 0.0
		for other in near(cand, check_r + _max_radius):
			var min_d := unit_radius + other.body_radius
			var d := cand.distance_to(other.position)
			if d < min_d:
				overlap += (min_d - d)
		if overlap <= 0.001:
			return cand
		if overlap < best_overlap:
			best_overlap = overlap
			best_pos = cand
	return best_pos


func max_radius() -> float:
	return _max_radius


func clear() -> void:
	_buckets.clear()
	_bucket_of_unit.clear()
	_large_units.clear()
	_max_radius = 12.0


func _recompute_max_radius() -> void:
	var m := 12.0
	for u in _large_units:
		if u != null and is_instance_valid(u) and u.body_radius > m:
			m = u.body_radius
	_max_radius = m


func _bucket_key(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / BUCKET_PX), floori(pos.y / BUCKET_PX))


func compute_push_displacement(
	unit: BattleUnit,
	max_hits: int = 16,
	max_scan: int = 48,
	max_push: float = 8.0,
	target_pos: Vector2 = Vector2.ZERO,
	has_target: bool = false
) -> Vector2:
	var push := Vector2.ZERO
	var pos := unit.position
	var team := unit.team
	var my_r := unit.body_radius
	var max_sq := max_push * max_push
	var hits := 0
	var scanned := 0

	for big in _large_units:
		if big == unit or big == null or big.is_dead or big.team != team:
			continue
		var delta_p := _pair_push(unit, pos, my_r, big, target_pos, has_target)
		if delta_p.length_squared() > 0.0:
			push += delta_p
			hits += 1

	var center := _bucket_key(pos)
	for offset in NEIGHBOR_OFFSETS:
		var bucket = _buckets.get(center + offset)
		if bucket == null:
			continue
		for other in bucket:
			if other == unit or other == null or other.is_dead or other.team != team:
				continue
			var other_u: BattleUnit = other
			if other_u.body_radius >= LARGE_RADIUS_THRESHOLD:
				continue
			scanned += 1
			var delta_p := _pair_push(unit, pos, my_r, other_u, target_pos, has_target)
			if delta_p.length_squared() > 0.0:
				push += delta_p
				hits += 1
				if hits >= max_hits:
					if push.length_squared() > max_sq:
						push = push.normalized() * max_push
					return push
			if scanned >= max_scan:
				if push.length_squared() > max_sq:
					push = push.normalized() * max_push
				return push

	if push.length_squared() > max_sq:
		push = push.normalized() * max_push
	return push


func _pair_push(
	unit: BattleUnit,
	pos: Vector2,
	my_r: float,
	other: BattleUnit,
	target_pos: Vector2,
	has_target: bool
) -> Vector2:
	var other_r := other.body_radius
	var ratio := other_r / maxf(my_r, 0.1)
	if ratio <= 1.0 / MASS_RATIO_THRESHOLD and SMALL_ON_BIG_PUSH <= 0.001:
		return Vector2.ZERO
	var min_d := (my_r + other_r) * SOFT_RADIUS_RATIO
	var other_pos := other.position
	var diff := pos - other_pos
	var d2 := diff.length_squared()
	if d2 >= min_d * min_d:
		return Vector2.ZERO
	var dir: Vector2
	var d: float
	if d2 <= 0.001:
		var ang := float((unit.get_instance_id() * 73) % 360) * PI / 180.0
		dir = Vector2.from_angle(ang)
		d = 0.01
	else:
		d = sqrt(d2)
		dir = diff / d
	var pen := min_d - d
	var mass_w := SMALL_ON_BIG_PUSH if ratio <= 1.0 / MASS_RATIO_THRESHOLD else clampf(ratio * ratio, 1.0, MASS_PUSH_MAX)
	var res := dir * pen * PBD_COMPLIANCE * mass_w
	if has_target and ratio >= MASS_RATIO_THRESHOLD:
		var fwd := target_pos - other_pos
		if fwd.length_squared() > 0.01:
			fwd = fwd.normalized()
			var cross_z := fwd.x * diff.y - fwd.y * diff.x
			var side_sign := signf(cross_z) if absf(cross_z) >= 0.01 else (1.0 if (unit.get_instance_id() & 1) == 0 else -1.0)
			var perp := Vector2(-fwd.y, fwd.x)
			res += perp * side_sign * pen * PBD_COMPLIANCE * TANGENT_PART_STRENGTH * clampf(ratio, 1.0, 2.8)
	return res
