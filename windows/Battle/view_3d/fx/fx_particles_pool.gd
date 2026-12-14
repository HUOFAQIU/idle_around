class_name FxParticlesPool
extends RefCounted

const INITIAL_DEBRIS := 260
const INITIAL_SPARKS := 320
const INITIAL_PUFFS := 160
const SPARK_SHADER := preload("res://windows/Battle/shaders/fx_spark_3d.gdshader")
const PUFF_SHADER := preload("res://windows/Battle/shaders/fx_puff_3d.gdshader")
const GRASS_CHUNK_COLOR := Color(0.46, 0.74, 0.28, 1.0)
const PUFF_WARM_WHITE := Color(0.95, 0.92, 0.84, 1.0)

var _debris_mm: MultiMesh
var _debris_buf := PackedFloat32Array()
var _debris: Array[Dictionary] = []

var _sparks_mm: MultiMesh
var _sparks_mat: ShaderMaterial
var _sparks_buf := PackedFloat32Array()
var _sparks: Array[Dictionary] = []
var _streaks: Array[Dictionary] = []

var _puffs_mm: MultiMesh
var _puffs_mat: ShaderMaterial
var _puffs_buf := PackedFloat32Array()
var _puffs: Array[Dictionary] = []


func init(owner: Node3D) -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var dmat := StandardMaterial3D.new()
	dmat.vertex_color_use_as_albedo = true
	dmat.roughness = 0.85
	_debris_mm = FxPoolUtil.create_mm_pool(owner, box, INITIAL_DEBRIS, dmat, true, false)
	_debris_buf.resize(INITIAL_DEBRIS * 16)

	var spark_quad := QuadMesh.new()
	spark_quad.size = Vector2(0.42, 0.42)
	_sparks_mat = ShaderMaterial.new()
	_sparks_mat.shader = SPARK_SHADER
	_sparks_mm = FxPoolUtil.create_mm_pool(
			owner,
			spark_quad,
			INITIAL_SPARKS,
			_sparks_mat,
			true,
			false
	)
	_sparks_buf.resize(INITIAL_SPARKS * 16)

	var puff_quad := QuadMesh.new()
	puff_quad.size = Vector2(1.4, 1.4)
	_puffs_mat = ShaderMaterial.new()
	_puffs_mat.shader = PUFF_SHADER
	_puffs_mm = FxPoolUtil.create_mm_pool(owner, puff_quad, INITIAL_PUFFS, _puffs_mat, true, true)
	_puffs_buf.resize(INITIAL_PUFFS * 20)


func get_spark_material() -> ShaderMaterial:
	return _sparks_mat


func get_puff_material() -> ShaderMaterial:
	return _puffs_mat


func clear() -> void:
	_debris.clear()
	_sparks.clear()
	_streaks.clear()
	_puffs.clear()
	if _debris_mm != null:
		_debris_mm.visible_instance_count = 0
	if _sparks_mm != null:
		_sparks_mm.visible_instance_count = 0
	if _puffs_mm != null:
		_puffs_mm.visible_instance_count = 0


func spawn_sparks(pos: Vector3, count: int, col: Color, spd: float = 3.8) -> void:
	for _i in range(count):
		var d := Vector3(randf_range(-1, 1), randf_range(0.35, 1.3), randf_range(-1, 1)).normalized()
		_sparks.append({
			"p": pos,
			"v": d * randf_range(spd * 0.45, spd),
			"col": col,
			"t": 0.0,
			"dur": randf_range(0.20, 0.38),
			"sz": randf_range(0.75, 1.35),
			"grav": 9.5,
		})


func spawn_status_particles(pos: Vector3, count: int, col: Color, rise_speed: float = 1.8) -> void:
	for _i in range(count):
		var ofs := Vector3(randf_range(-0.36, 0.36), randf_range(0.12, 0.42), randf_range(-0.36, 0.36))
		var vel := Vector3(
				randf_range(-0.55, 0.55),
				randf_range(rise_speed * 0.65, rise_speed),
				randf_range(-0.55, 0.55)
		)
		_sparks.append({
			"p": pos + ofs,
			"v": vel,
			"col": col,
			"t": 0.0,
			"dur": randf_range(0.34, 0.58),
			"sz": randf_range(0.85, 1.35),
			"grav": 1.2,
		})


func spawn_poison(pos: Vector3, scale_val: float, cue: BattleCueDef) -> void:
	# why: 吹箭命中和首次施毒可能在同一帧落在同一个目标上。
	for i in range(_puffs.size() - 1, -1, -1):
		var previous := _puffs[i]
		if float(previous["t"]) > 0.0:
			break
		if previous.get("poison_origin") == pos:
			return
	var phase := randf() * TAU
	var radius := cue.radius * scale_val
	for i in range(cue.spark_count):
		var angle := phase + TAU * float(i) / float(cue.spark_count)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var dur := cue.duration * randf_range(0.73, 1.08)
		_puffs.append({
			"poison_origin": pos,
			"p": pos + dir * (radius * 0.34),
			"v": (dir * radius * 0.65 + Vector3.UP * cue.rise * randf_range(0.8, 1.3)) / dur,
			"col": cue.color,
			"t": 0.0, "dur": dur, "drag": 0.35,
			"rot": angle, "rv": 0.0,
			"sz": radius * (0.64 if i == 0 else randf_range(0.36, 0.54)),
		})


func spawn_wisp_streak(
		from_pos: Vector3,
		to_pos: Vector3,
		col: Color,
		dur: float = 0.12,
		scale_val: float = 1.0
) -> void:
	var delta := to_pos - from_pos
	var dist := delta.length()
	var side := Vector3(-delta.z, 0.0, delta.x)
	if side.length_squared() > 0.0001:
		side = side.normalized()
	else:
		side = Vector3.RIGHT
	var arc_h := clampf(dist * 0.16, 0.24, 0.85)
	var curve_side := randf_range(-0.38, 0.38) * clampf(dist * 0.25, 0.25, 1.0)
	var mid := (from_pos + to_pos) * 0.5 + Vector3(0.0, arc_h, 0.0) + side * curve_side
	_streaks.append({
		"a": from_pos,
		"m": mid,
		"b": to_pos,
		"col": col,
		"t": 0.0,
		"dur": clampf(dur, 0.07, 0.26),
		"sc": clampf(scale_val, 0.6, 1.6),
	})


func spawn_cast_motes(origin_pos: Vector3, col: Color, count: int = 4) -> void:
	for _i in range(count):
		var ang := randf() * TAU
		var rad := randf_range(0.14, 0.42)
		var ofs := Vector3(cos(ang) * rad, randf_range(-0.08, 0.22), sin(ang) * rad)
		var vel := Vector3(cos(ang) * 0.45, randf_range(1.25, 2.25), sin(ang) * 0.45)
		_sparks.append({
			"p": origin_pos + ofs,
			"v": vel,
			"col": col,
			"t": 0.0,
			"dur": randf_range(0.24, 0.42),
			"sz": randf_range(0.65, 1.05),
			"grav": 0.8,
		})


func spawn_trail_dot(pos: Vector3, col: Color) -> void:
	_sparks.append({
		"p": pos,
		"v": Vector3(randf_range(-0.18, 0.18), randf_range(0.05, 0.25), randf_range(-0.18, 0.18)),
		"col": col,
		"t": 0.0,
		"dur": 0.16,
		"sz": 0.52,
		"grav": 0.25,
	})


func spawn_shatter(pos: Vector3, sc: float, col: Color, dir: Vector3) -> void:
	var n: int = 5
	for _i in range(n):
		var v := dir + Vector3(randf_range(-2.2, 2.2), randf_range(1.8, 4.4), randf_range(-2.2, 2.2))
		_debris.append({
			"p": pos + Vector3(randf_range(-0.2, 0.2), randf_range(0.15, 0.7), randf_range(-0.2, 0.2)),
			"v": v,
			"r": Vector3(randf() * TAU, randf() * TAU, randf() * TAU),
			"rv": Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8)),
			"sz": randf_range(0.12, 0.22) * sc,
			"col": col * randf_range(0.85, 1.15),
			"t": 0.0,
			"dur": randf_range(0.45, 0.85),
		})
	var puff_n: int = 4
	var tint := col.lerp(PUFF_WARM_WHITE, 0.65)
	for i in range(puff_n):
		var ang := (float(i) / maxf(float(puff_n), 1.0)) * TAU + randf_range(-0.4, 0.4)
		var out_dir := Vector3(cos(ang), 0.0, sin(ang))
		_puffs.append({
			"p": pos + Vector3(0.0, 0.44 * sc, 0.0) + out_dir * (0.18 * sc),
			"v": out_dir * randf_range(0.9, 1.8) + Vector3(0.0, randf_range(0.6, 1.4), 0.0),
			"rot": randf() * TAU,
			"rv": randf_range(-2.2, 2.2),
			"sz": randf_range(0.45, 0.72) * sc,
			"col": tint,
			"t": 0.0,
			"dur": randf_range(0.32, 0.48),
			"drag": 4.2,
		})


func spawn_slam_burst(center: Vector3, radius: float, rock_col: Color, dust_col: Color) -> void:
	var rock_n: int = 14
	for i in range(rock_n):
		var ang := (float(i) / maxf(float(rock_n), 1.0)) * TAU + randf_range(-0.22, 0.22)
		var dist := randf_range(0.5, minf(radius * 0.45, 2.8))
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var spawn_p := center + dir * dist + Vector3(0.0, randf_range(0.32, 0.48), 0.0)
		var vel := dir * randf_range(2.2, 4.8) + Vector3(0.0, randf_range(2.2, 4.2), 0.0)
		var chunk_col := GRASS_CHUNK_COLOR if (i % 3 == 0) else rock_col
		_debris.append({
			"p": spawn_p,
			"v": vel,
			"r": Vector3(randf() * TAU, randf() * TAU, randf() * TAU),
			"rv": Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0)),
			"col": chunk_col * randf_range(0.90, 1.12),
			"t": 0.0,
			"dur": randf_range(0.36, 0.58),
			"sz": randf_range(0.15, 0.32),
		})

	var puff_n: int = 9
	var puff_ring := clampf(radius * 0.28, 0.65, 2.4)
	for i in range(puff_n):
		var ang := (float(i) / maxf(float(puff_n), 1.0)) * TAU + randf_range(-0.18, 0.18)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var p_col := PUFF_WARM_WHITE.lerp(dust_col, randf_range(0.18, 0.48))
		_puffs.append({
			"p": (
					center
					+ dir * (puff_ring * randf_range(0.65, 1.15))
					+ Vector3(0.0, randf_range(0.42, 0.64), 0.0)
			),
			"v": dir * randf_range(2.6, 5.4) + Vector3(0.0, randf_range(0.45, 1.15), 0.0),
			"rot": randf() * TAU,
			"rv": randf_range(-2.4, 2.4),
			"sz": randf_range(0.55, 0.92),
			"col": p_col,
			"t": 0.0,
			"dur": randf_range(0.36, 0.54),
			"drag": 4.8,
		})

	var spark_n: int = 5
	for i in range(spark_n):
		var ang := (float(i) / maxf(float(spark_n), 1.0)) * TAU + randf_range(-0.20, 0.20)
		var dist := randf_range(0.6, minf(radius * 0.5, 3.2))
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		_sparks.append({
			"p": center + dir * dist + Vector3(0.0, randf_range(0.42, 0.62), 0.0),
			"v": dir * randf_range(2.4, 4.8) + Vector3(0.0, randf_range(1.4, 2.8), 0.0),
			"col": dust_col,
			"t": 0.0,
			"dur": randf_range(0.24, 0.40),
			"sz": randf_range(0.85, 1.35),
			"grav": 6.5,
		})


func write_spark(sc: int, pos: Vector3, sz: float, col: Color, alpha: float) -> int:
	if _sparks_mm == null:
		return sc
	if sc >= _sparks_mm.instance_count:
		_sparks_buf = FxPoolUtil.ensure_mm_capacity(_sparks_mm, _sparks_buf, sc + 1, 16)
	var off := sc * 16
	_sparks_buf[off] = sz
	_sparks_buf[off + 1] = 0.0
	_sparks_buf[off + 2] = 0.0
	_sparks_buf[off + 3] = pos.x
	_sparks_buf[off + 4] = 0.0
	_sparks_buf[off + 5] = sz
	_sparks_buf[off + 6] = 0.0
	_sparks_buf[off + 7] = pos.y
	_sparks_buf[off + 8] = 0.0
	_sparks_buf[off + 9] = 0.0
	_sparks_buf[off + 10] = sz
	_sparks_buf[off + 11] = pos.z
	_sparks_buf[off + 12] = col.r
	_sparks_buf[off + 13] = col.g
	_sparks_buf[off + 14] = col.b
	_sparks_buf[off + 15] = alpha
	return sc + 1


func step_debris(dt: float, height_fn: Callable) -> void:
	if _debris_mm != null:
		_debris_buf = FxPoolUtil.ensure_mm_capacity(_debris_mm, _debris_buf, _debris.size(), 16)
		var dc: int = 0
		for i in range(_debris.size() - 1, -1, -1):
			var d := _debris[i]
			d["t"] = float(d["t"]) + dt
			if float(d["t"]) >= float(d["dur"]):
				_debris.remove_at(i)
				continue
			var v: Vector3 = d["v"]
			v.y -= 14.0 * dt
			var p: Vector3 = d["p"] + v * dt
			var gy: float = height_fn.call(p.x, p.z)
			if p.y < gy + 0.26:
				p.y = gy + 0.26
				v.y = absf(v.y) * 0.35
				v.x *= 0.72
				v.z *= 0.72
			d["p"] = p
			d["v"] = v
			var r: Vector3 = d["r"] + (d["rv"] as Vector3) * dt
			d["r"] = r
			var fade := 1.0 - float(d["t"]) / float(d["dur"])
			var s := float(d["sz"]) * clampf(fade * 1.6, 0.05, 1.0)
			var bas := Basis.from_euler(r).scaled(Vector3(s, s, s))
			var off := dc * 16
			_debris_buf[off] = bas.x.x
			_debris_buf[off + 1] = bas.y.x
			_debris_buf[off + 2] = bas.z.x
			_debris_buf[off + 3] = p.x
			_debris_buf[off + 4] = bas.x.y
			_debris_buf[off + 5] = bas.y.y
			_debris_buf[off + 6] = bas.z.y
			_debris_buf[off + 7] = p.y
			_debris_buf[off + 8] = bas.x.z
			_debris_buf[off + 9] = bas.y.z
			_debris_buf[off + 10] = bas.z.z
			_debris_buf[off + 11] = p.z
			var col: Color = d["col"]
			_debris_buf[off + 12] = col.r
			_debris_buf[off + 13] = col.g
			_debris_buf[off + 14] = col.b
			_debris_buf[off + 15] = 1.0
			dc += 1
		_debris_mm.visible_instance_count = dc
		if dc > 0:
			_debris_mm.buffer = _debris_buf
	_step_puffs(dt)


func _step_puffs(dt: float) -> void:
	if _puffs_mm == null:
		return
	_puffs_buf = FxPoolUtil.ensure_mm_capacity(_puffs_mm, _puffs_buf, _puffs.size(), 20)
	var pc: int = 0
	for i in range(_puffs.size() - 1, -1, -1):
		var pf := _puffs[i]
		pf["t"] = float(pf["t"]) + dt
		var dur := float(pf["dur"])
		if float(pf["t"]) >= dur:
			_puffs.remove_at(i)
			continue
		var u := clampf(float(pf["t"]) / dur, 0.0, 1.0)
		var drag := maxf(1.0 - float(pf.get("drag", 4.5)) * dt, 0.0)
		var v: Vector3 = (pf["v"] as Vector3) * drag
		var p: Vector3 = (pf["p"] as Vector3) + v * dt
		var rot := float(pf["rot"]) + float(pf["rv"]) * dt
		pf["v"] = v
		pf["p"] = p
		pf["rot"] = rot
		var grow := lerpf(0.62, 1.38, 1.0 - pow(1.0 - u, 2.0))
		var s := float(pf["sz"]) * grow
		if s <= 0.02:
			continue
		var off := pc * 20
		_puffs_buf[off] = s
		_puffs_buf[off + 1] = 0.0
		_puffs_buf[off + 2] = 0.0
		_puffs_buf[off + 3] = p.x
		_puffs_buf[off + 4] = 0.0
		_puffs_buf[off + 5] = s
		_puffs_buf[off + 6] = 0.0
		_puffs_buf[off + 7] = p.y
		_puffs_buf[off + 8] = 0.0
		_puffs_buf[off + 9] = 0.0
		_puffs_buf[off + 10] = s
		_puffs_buf[off + 11] = p.z
		var col: Color = pf["col"]
		_puffs_buf[off + 12] = col.r
		_puffs_buf[off + 13] = col.g
		_puffs_buf[off + 14] = col.b
		_puffs_buf[off + 15] = col.a if pf.has("poison_origin") else 0.85
		_puffs_buf[off + 16] = rot
		_puffs_buf[off + 17] = u
		_puffs_buf[off + 18] = 1.0 if pf.has("poison_origin") else 0.0
		_puffs_buf[off + 19] = 0.0
		pc += 1
	_puffs_mm.visible_instance_count = pc
	if pc > 0:
		_puffs_mm.buffer = _puffs_buf


func step_sparks_begin(dt: float) -> int:
	var sc: int = 0
	for i in range(_sparks.size() - 1, -1, -1):
		var sp := _sparks[i]
		sp["t"] = float(sp["t"]) + dt
		if float(sp["t"]) >= float(sp["dur"]):
			_sparks.remove_at(i)
			continue
		var v: Vector3 = sp["v"]
		v.y -= float(sp.get("grav", 9.5)) * dt
		var p: Vector3 = sp["p"] + v * dt
		sp["p"] = p
		sp["v"] = v
		var fade := 1.0 - float(sp["t"]) / float(sp["dur"])
		var s := float(sp["sz"]) * clampf(0.45 + fade * 0.85, 0.2, 1.3)
		var alpha := clampf(fade * 1.35, 0.0, 1.0)
		sc = write_spark(sc, p, s, sp["col"] as Color, alpha)
	sc = _step_streaks(dt, sc)
	return sc


func _step_streaks(dt: float, sc: int) -> int:
	for i in range(_streaks.size() - 1, -1, -1):
		var st := _streaks[i]
		st["t"] = float(st["t"]) + dt
		var dur := float(st["dur"])
		var life_u := float(st["t"]) / dur
		if life_u >= 1.35:
			_streaks.remove_at(i)
			continue
		var a: Vector3 = st["a"]
		var m: Vector3 = st["m"]
		var b: Vector3 = st["b"]
		var col: Color = st["col"]
		var base_sz := float(st["sc"])
		for k in range(5):
			var u := life_u - float(k) * 0.09
			if u < 0.0 or u > 1.0:
				continue
			var inv := 1.0 - u
			var pos := a * (inv * inv) + m * (2.0 * inv * u) + b * (u * u)
			var tail_w := 1.0 - float(k) * 0.18
			var sz := base_sz * lerpf(1.25, 0.45, float(k) / 4.0)
			var alpha := clampf(tail_w * (1.0 - maxf(0.0, life_u - 0.85) * 2.0), 0.0, 1.0)
			sc = write_spark(sc, pos, sz, col, alpha)
	return sc


func step_sparks_commit(sc: int) -> void:
	if _sparks_mm == null:
		return
	_sparks_mm.visible_instance_count = sc
	if sc > 0:
		_sparks_mm.buffer = _sparks_buf
