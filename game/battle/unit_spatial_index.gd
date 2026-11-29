class_name UnitSpatialIndex extends RefCounted

const BUCKET_PX: float = 36.0
const SOFT_RADIUS_RATIO: float = 0.66
const SOFT_STIFFNESS: float = 5.0
const MASS_RATIO_THRESHOLD: float = 1.15
const SMALL_ON_BIG_PUSH: float = 0.0
const MASS_PUSH_MAX: float = 6.0
const TANGENT_PART_STRENGTH: float = 1.65

var _buckets: Dictionary = {}
var _bucket_of_unit: Dictionary = {}
var _max_radius: float = 16.0


func register(unit: BattleUnit) -> void:
	var key := _bucket_key(unit.position)
	var bucket: Array = _buckets.get(key, [])
	bucket.append(unit)
	_buckets[key] = bucket
	_bucket_of_unit[unit.get_instance_id()] = key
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


func update(unit: BattleUnit) -> void:
	var id := unit.get_instance_id()
	var new_key := _bucket_key(unit.position)
	if _bucket_of_unit.get(id) == new_key:
		return
	unregister(unit)
	register(unit)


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


func max_radius() -> float:
	return _max_radius


func clear() -> void:
	_buckets.clear()
	_bucket_of_unit.clear()
	_max_radius = 16.0


func _bucket_key(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / BUCKET_PX), floori(pos.y / BUCKET_PX))


func compute_separation(
	unit: BattleUnit,
	max_hits: int = 10,
	max_scan: int = 32,
	max_speed: float = 12.0,
	target_pos: Vector2 = Vector2.ZERO,
	has_target: bool = false
) -> Vector2:
	var sep := Vector2.ZERO
	var pos := unit.position
	var team := unit.team
	var my_r := unit.body_radius
	var center := _bucket_key(pos)
	var search_r := (my_r + _max_radius) * SOFT_RADIUS_RATIO
	var span := clampi(int(ceil(search_r / BUCKET_PX)), 1, 3)
	var max_sq := max_speed * max_speed
	var hits := 0
	var scanned := 0
	for ox in range(-span, span + 1):
		for oy in range(-span, span + 1):
			var bucket = _buckets.get(Vector2i(center.x + ox, center.y + oy))
			if bucket == null:
				continue
			for other in bucket:
				if other == unit or other == null or other.is_dead or other.team != team:
					continue
				scanned += 1
				var other_r: float = other.body_radius
				var ratio: float = other_r / maxf(my_r, 0.1)
				if ratio <= 1.0 / MASS_RATIO_THRESHOLD and SMALL_ON_BIG_PUSH <= 0.001:
					if scanned >= max_scan:
						if sep.length_squared() > max_sq:
							sep = sep.normalized() * max_speed
						return sep
					continue
				var min_d: float = (my_r + other_r) * SOFT_RADIUS_RATIO
				var other_pos: Vector2 = other.position
				var diff: Vector2 = pos - other_pos
				var d2 := diff.length_squared()
				if d2 > 0.001 and d2 < min_d * min_d:
					var d := sqrt(d2)
					var pen := min_d - d
					var mass_w := SMALL_ON_BIG_PUSH if ratio <= 1.0 / MASS_RATIO_THRESHOLD else clampf(ratio * ratio, 1.0, MASS_PUSH_MAX)
					sep += (diff / d) * pen * SOFT_STIFFNESS * mass_w
					if has_target and ratio >= MASS_RATIO_THRESHOLD:
						var fwd: Vector2 = target_pos - other_pos
						if fwd.length_squared() > 0.01:
							fwd = fwd.normalized()
							var cross_z: float = fwd.x * diff.y - fwd.y * diff.x
							var side_sign := signf(cross_z) if absf(cross_z) >= 0.01 else (1.0 if (unit.get_instance_id() & 1) == 0 else -1.0)
							var perp := Vector2(-fwd.y, fwd.x)
							sep += perp * side_sign * pen * SOFT_STIFFNESS * TANGENT_PART_STRENGTH * clampf(ratio, 1.0, 3.0)
					hits += 1
					if hits >= max_hits:
						if sep.length_squared() > max_sq:
							sep = sep.normalized() * max_speed
						return sep
				if scanned >= max_scan:
					if sep.length_squared() > max_sq:
						sep = sep.normalized() * max_speed
					return sep
	if sep.length_squared() > max_sq:
		sep = sep.normalized() * max_speed
	return sep
