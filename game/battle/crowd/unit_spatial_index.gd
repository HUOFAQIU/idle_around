class_name UnitSpatialIndex
extends RefCounted

const BUCKET_PX: float = 36.0
const INV_BUCKET_PX: float = 1.0 / BUCKET_PX
const GRID_DIM: int = 64
const GRID_CELLS: int = GRID_DIM * GRID_DIM
const HALF_WORLD: float = float(GRID_DIM) * BUCKET_PX * 0.5
const INITIAL_CAPACITY: int = 256

const LARGE_RADIUS_THRESHOLD: float = 12.0
const SOFT_RADIUS_RATIO: float = 1.0
const PBD_COMPLIANCE: float = 0.45
const MASS_RATIO_THRESHOLD: float = 1.15
const SMALL_ON_BIG_PUSH: float = 0.0
const MASS_PUSH_MAX: float = 4.0
const TANGENT_PART_STRENGTH: float = 1.45

var _units: Array[BattleUnit] = []
var _px: PackedFloat32Array = PackedFloat32Array()
var _py: PackedFloat32Array = PackedFloat32Array()
var _pr: PackedFloat32Array = PackedFloat32Array()
var _team: PackedByteArray = PackedByteArray()
var _alive: PackedByteArray = PackedByteArray()
var _uid_low: PackedInt32Array = PackedInt32Array()
var _cell: PackedInt32Array = PackedInt32Array()
var _next: PackedInt32Array = PackedInt32Array()
var _cell_head: PackedInt32Array = PackedInt32Array()
var _large_slots: PackedInt32Array = PackedInt32Array()

var _slot_of_id: Dictionary = {}
var _count: int = 0
var _capacity: int = 0
var _max_radius: float = 12.0
var _grid_dirty: bool = true


func _init() -> void:
	_cell_head.resize(GRID_CELLS)
	_cell_head.fill(-1)
	_ensure_capacity(INITIAL_CAPACITY)


func register(unit: BattleUnit) -> void:
	if unit == null:
		return
	var id := unit.get_instance_id()
	if _slot_of_id.has(id):
		update(unit)
		return
	if _count >= _capacity:
		_ensure_capacity(maxi(_capacity * 2, INITIAL_CAPACITY))
	var slot := _count
	_count += 1
	_units[slot] = unit
	_px[slot] = unit.position.x
	_py[slot] = unit.position.y
	_pr[slot] = unit.body_radius
	_team[slot] = int(unit.team)
	_alive[slot] = 0 if unit.is_dead else 1
	_uid_low[slot] = id & 0x7FFFFFFF
	_slot_of_id[id] = slot
	if unit.body_radius >= LARGE_RADIUS_THRESHOLD:
		_large_slots.append(slot)
	if unit.body_radius > _max_radius:
		_max_radius = unit.body_radius
	if not _grid_dirty and _alive[slot] != 0:
		var cx := clampi(int(floorf((unit.position.x + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
		var cy := clampi(int(floorf((unit.position.y + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
		var c := cy * GRID_DIM + cx
		_cell[slot] = c
		_next[slot] = _cell_head[c]
		_cell_head[c] = slot
	else:
		_cell[slot] = -1
		_next[slot] = -1
		_grid_dirty = true


func unregister(unit: BattleUnit) -> void:
	if unit == null:
		return
	var id := unit.get_instance_id()
	if not _slot_of_id.has(id):
		return
	var slot := int(_slot_of_id[id])
	_slot_of_id.erase(id)
	var last := _count - 1
	_count = last
	if slot != last:
		var moved := _units[last]
		_units[slot] = moved
		_px[slot] = _px[last]
		_py[slot] = _py[last]
		_pr[slot] = _pr[last]
		_team[slot] = _team[last]
		_alive[slot] = _alive[last]
		_uid_low[slot] = _uid_low[last]
		if moved != null:
			_slot_of_id[moved.get_instance_id()] = slot
	_units[last] = null
	_rebuild_large_slots()
	_grid_dirty = true


func update(unit: BattleUnit) -> void:
	if unit == null:
		return
	var id := unit.get_instance_id()
	if not _slot_of_id.has(id):
		return
	var slot := int(_slot_of_id[id])
	var x := unit.position.x
	var y := unit.position.y
	_px[slot] = x
	_py[slot] = y
	_pr[slot] = unit.body_radius
	_alive[slot] = 0 if unit.is_dead else 1
	var cx := clampi(int(floorf((x + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
	var cy := clampi(int(floorf((y + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
	if cy * GRID_DIM + cx != _cell[slot]:
		_grid_dirty = true


func rebuild_grid() -> void:
	_cell_head.fill(-1)
	for i in _count:
		var u := _units[i]
		if u == null or u.is_dead:
			_alive[i] = 0
			_cell[i] = -1
			_next[i] = -1
			continue
		var x := u.position.x
		var y := u.position.y
		_px[i] = x
		_py[i] = y
		_pr[i] = u.body_radius
		_alive[i] = 1
		var cx := clampi(int(floorf((x + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
		var cy := clampi(int(floorf((y + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
		var c := cy * GRID_DIM + cx
		_cell[i] = c
		_next[i] = _cell_head[c]
		_cell_head[c] = i
	_grid_dirty = false


func near(pos: Vector2, radius: float) -> Array[BattleUnit]:
	if _grid_dirty:
		rebuild_grid()
	var result: Array[BattleUnit] = []
	var key_radius := int(ceil(radius * INV_BUCKET_PX))
	var cx := clampi(int(floorf((pos.x + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
	var cy := clampi(int(floorf((pos.y + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
	var x0 := maxi(cx - key_radius, 0)
	var x1 := mini(cx + key_radius, GRID_DIM - 1)
	var y0 := maxi(cy - key_radius, 0)
	var y1 := mini(cy + key_radius, GRID_DIM - 1)
	var r2 := radius * radius
	var qx := pos.x
	var qy := pos.y
	for gy in range(y0, y1 + 1):
		var row := gy * GRID_DIM
		for gx in range(x0, x1 + 1):
			var cursor := _cell_head[row + gx]
			while cursor != -1:
				var i := cursor
				cursor = _next[i]
				if _alive[i] == 0:
					continue
				var dx := qx - _px[i]
				var dy := qy - _py[i]
				if not (dx * dx + dy * dy <= r2):
					continue
				var u := _units[i]
				if u != null and not u.is_dead:
					result.append(u)
	return result


func find_clear_spawn_pos(
		origin: Vector2,
		distance_range: Vector2,
		unit_radius: float,
		rng: RandomNumberGenerator,
		samples: int = 4
) -> Vector2:
	if _grid_dirty:
		rebuild_grid()
	var best_pos := origin + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(
			distance_range.x,
			distance_range.y
	)
	var best_overlap := INF
	var check_r := maxf(unit_radius * 2.2, 16.0) + _max_radius
	var key_r := int(ceil(check_r * INV_BUCKET_PX))
	for _i in range(maxi(samples, 1)):
		var r := rng.randf_range(distance_range.x, distance_range.y)
		var cand := origin + Vector2.from_angle(rng.randf() * TAU) * r
		var cx := clampi(int(floorf((cand.x + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
		var cy := clampi(int(floorf((cand.y + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
		var x0 := maxi(cx - key_r, 0)
		var x1 := mini(cx + key_r, GRID_DIM - 1)
		var y0 := maxi(cy - key_r, 0)
		var y1 := mini(cy + key_r, GRID_DIM - 1)
		var overlap: float = 0.0
		for gy in range(y0, y1 + 1):
			var row := gy * GRID_DIM
			for gx in range(x0, x1 + 1):
				var j := _cell_head[row + gx]
				while j != -1:
					var min_d := unit_radius + _pr[j]
					var dx := cand.x - _px[j]
					var dy := cand.y - _py[j]
					var d2 := dx * dx + dy * dy
					var overlaps := _alive[j] != 0 and d2 < min_d * min_d
					overlap += min_d - sqrt(d2) if overlaps else 0.0
					j = _next[j]
		if overlap <= 0.001:
			return cand
		if overlap < best_overlap:
			best_overlap = overlap
			best_pos = cand
	return best_pos


func max_radius() -> float:
	return _max_radius


func clear() -> void:
	for i in _count:
		_units[i] = null
	_count = 0
	_slot_of_id.clear()
	_large_slots.clear()
	_cell_head.fill(-1)
	_max_radius = 12.0
	_grid_dirty = false


func compute_push_displacement(
		unit: BattleUnit,
		limits: Vector2i = Vector2i(16, 48),
		max_push: float = 8.0,
		target_pos: Vector2 = Vector2.ZERO,
		has_target: bool = false
) -> Vector2:
	if unit == null:
		return Vector2.ZERO
	var my_slot := int(_slot_of_id.get(unit.get_instance_id(), -1))
	var pos_x := unit.position.x
	var pos_y := unit.position.y
	var my_r := unit.body_radius
	var inv_my_r := 1.0 / maxf(my_r, 0.1)
	var team_b := int(unit.team)
	var my_uid := unit.get_instance_id() & 0x7FFFFFFF
	var tx := target_pos.x
	var ty := target_pos.y
	var max_sq := max_push * max_push

	var push_x: float = 0.0
	var push_y: float = 0.0
	var hits: int = 0
	var scanned: int = 0

	for k in _large_slots.size():
		var j := _large_slots[k]
		if not _is_push_neighbor(j, my_slot, team_b, false):
			continue
		var dp := _pair_push_soa(my_uid, pos_x, pos_y, my_r, inv_my_r, j, tx, ty, has_target)
		push_x += dp.x
		push_y += dp.y
		hits += int(dp != Vector2.ZERO)

	var cx := clampi(int(floorf((pos_x + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
	var cy := clampi(int(floorf((pos_y + HALF_WORLD) * INV_BUCKET_PX)), 0, GRID_DIM - 1)
	var x0 := maxi(cx - 1, 0)
	var x1 := mini(cx + 1, GRID_DIM - 1)
	var y0 := maxi(cy - 1, 0)
	var y1 := mini(cy + 1, GRID_DIM - 1)

	for gy in range(y0, y1 + 1):
		var row := gy * GRID_DIM
		for gx in range(x0, x1 + 1):
			var cursor := _cell_head[row + gx]
			while cursor != -1:
				var j := cursor
				cursor = _next[j]
				if not _is_push_neighbor(j, my_slot, team_b, true):
					continue
				scanned += 1
				var dp := _pair_push_soa(my_uid, pos_x, pos_y, my_r, inv_my_r, j, tx, ty, has_target)
				var hit := dp != Vector2.ZERO
				if hit:
					push_x += dp.x
					push_y += dp.y
					hits += 1
				if _push_limit_reached(scanned, limits.y, hits, limits.x, hit):
					return _clamp_push(push_x, push_y, max_push, max_sq)

	return _clamp_push(push_x, push_y, max_push, max_sq)


func _is_push_neighbor(j: int, my_slot: int, team_b: int, small_only: bool) -> bool:
	return j != my_slot and _alive[j] != 0 and _team[j] == team_b and (
			not small_only or _pr[j] < LARGE_RADIUS_THRESHOLD
	)


func _push_limit_reached(scanned: int, max_scan: int, hits: int, max_hits: int, hit: bool) -> bool:
	# why: 大型单位也计入 hits，但只在普通单位命中时检查命中上限。
	return scanned >= max_scan or (hit and hits >= max_hits)


func _pair_push_soa(
		my_uid: int,
		pos_x: float,
		pos_y: float,
		my_r: float,
		inv_my_r: float,
		j: int,
		tx: float,
		ty: float,
		has_target: bool
) -> Vector2:
	var other_r := _pr[j]
	var ratio := other_r * inv_my_r
	if ratio <= 1.0 / MASS_RATIO_THRESHOLD and SMALL_ON_BIG_PUSH <= 0.001:
		return Vector2.ZERO
	var min_d := (my_r + other_r) * SOFT_RADIUS_RATIO
	var ox := _px[j]
	var oy := _py[j]
	var dx := pos_x - ox
	var dy := pos_y - oy
	var d2 := dx * dx + dy * dy
	if d2 >= min_d * min_d:
		return Vector2.ZERO
	var dir_x: float
	var dir_y: float
	var d: float
	if d2 <= 0.001:
		var ang := float((my_uid * 73) % 360) * PI / 180.0
		dir_x = cos(ang)
		dir_y = sin(ang)
		d = 0.01
	else:
		d = sqrt(d2)
		var inv_d := 1.0 / d
		dir_x = dx * inv_d
		dir_y = dy * inv_d
	var pen := min_d - d
	var mass_w := SMALL_ON_BIG_PUSH if ratio <= 1.0 / MASS_RATIO_THRESHOLD else clampf(
			ratio * ratio,
			1.0,
			MASS_PUSH_MAX
	)
	var scale := pen * PBD_COMPLIANCE * mass_w
	var rx := dir_x * scale
	var ry := dir_y * scale
	if has_target and ratio >= MASS_RATIO_THRESHOLD:
		var fx := tx - ox
		var fy := ty - oy
		var f2 := fx * fx + fy * fy
		if f2 > 0.01:
			var inv_f := 1.0 / sqrt(f2)
			fx *= inv_f
			fy *= inv_f
			var cross_z := fx * dy - fy * dx
			var side_sign := _tangent_side(cross_z, my_uid)
			var ts := side_sign * pen * PBD_COMPLIANCE * TANGENT_PART_STRENGTH * clampf(ratio, 1.0, 2.8)
			rx += (-fy) * ts
			ry += fx * ts
	return Vector2(rx, ry)


func _tangent_side(cross_z: float, my_uid: int) -> float:
	if absf(cross_z) >= 0.01:
		return signf(cross_z)
	return 1.0 if (my_uid & 1) == 0 else -1.0


func _clamp_push(px: float, py: float, max_push: float, max_sq: float) -> Vector2:
	var sq := px * px + py * py
	if sq > max_sq:
		var inv := max_push / sqrt(sq)
		return Vector2(px * inv, py * inv)
	return Vector2(px, py)


func _ensure_capacity(new_cap: int) -> void:
	if new_cap <= _capacity:
		return
	_capacity = new_cap
	_units.resize(new_cap)
	_px.resize(new_cap)
	_py.resize(new_cap)
	_pr.resize(new_cap)
	_team.resize(new_cap)
	_alive.resize(new_cap)
	_uid_low.resize(new_cap)
	_cell.resize(new_cap)
	_next.resize(new_cap)


func _rebuild_large_slots() -> void:
	_large_slots.clear()
	var m: float = 12.0
	for i in _count:
		var r := _pr[i]
		if r >= LARGE_RADIUS_THRESHOLD:
			_large_slots.append(i)
		if r > m:
			m = r
	_max_radius = m
