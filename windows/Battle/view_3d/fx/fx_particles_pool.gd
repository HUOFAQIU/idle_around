class_name FxParticlesPool
extends RefCounted

const MAX_DEBRIS := 260
const MAX_SPARKS := 260
const SPARK_TEX_PATH := "res://windows/Battle/assets/textures/particle_soft.png"

var _debris_mm: MultiMesh
var _debris_buf := PackedFloat32Array()
var _debris: Array[Dictionary] = []

var _sparks_mm: MultiMesh
var _sparks_buf := PackedFloat32Array()
var _sparks: Array[Dictionary] = []


func init(owner: Node3D) -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var dmat := StandardMaterial3D.new()
	dmat.vertex_color_use_as_albedo = true
	dmat.roughness = 0.85
	_debris_mm = FxPoolUtil.create_mm_pool(owner, box, MAX_DEBRIS, dmat, true, false)
	_debris_buf.resize(MAX_DEBRIS * 16)

	var sq := QuadMesh.new()
	sq.size = Vector2(0.18, 0.18)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	smat.vertex_color_use_as_albedo = true
	smat.no_depth_test = false
	if ResourceLoader.exists(SPARK_TEX_PATH):
		smat.albedo_texture = load(SPARK_TEX_PATH)
	_sparks_mm = FxPoolUtil.create_mm_pool(owner, sq, MAX_SPARKS, smat, true, false)
	_sparks_buf.resize(MAX_SPARKS * 16)


func clear() -> void:
	_debris.clear()
	_sparks.clear()
	if _debris_mm != null:
		_debris_mm.visible_instance_count = 0
	if _sparks_mm != null:
		_sparks_mm.visible_instance_count = 0


func spawn_sparks(pos: Vector3, count: int, col: Color, spd: float = 3.8) -> void:
	for _i in range(count):
		if _sparks.size() >= MAX_SPARKS:
			break
		var d := Vector3(randf_range(-1, 1), randf_range(0.35, 1.3), randf_range(-1, 1)).normalized()
		_sparks.append({
			"p": pos,
			"v": d * randf_range(spd * 0.45, spd),
			"col": col,
			"t": 0.0,
			"dur": randf_range(0.18, 0.38),
			"sz": randf_range(0.7, 1.4),
			"grav": 9.5,
		})


func spawn_status_particles(pos: Vector3, count: int, col: Color, rise_speed: float = 1.8) -> void:
	for _i in range(count):
		if _sparks.size() >= MAX_SPARKS:
			break
		var ofs := Vector3(randf_range(-0.32, 0.32), randf_range(0.05, 0.35), randf_range(-0.32, 0.32))
		var vel := Vector3(randf_range(-0.55, 0.55), randf_range(rise_speed * 0.65, rise_speed), randf_range(-0.55, 0.55))
		_sparks.append({
			"p": pos + ofs,
			"v": vel,
			"col": col,
			"t": 0.0,
			"dur": randf_range(0.32, 0.58),
			"sz": randf_range(0.8, 1.45),
			"grav": 1.2,
		})


func spawn_shatter(pos: Vector3, sc: float, col: Color, dir: Vector3) -> void:
	var n := mini(5, MAX_DEBRIS - _debris.size())
	for _i in range(n):
		var v := dir + Vector3(randf_range(-2.2, 2.2), randf_range(1.8, 4.4), randf_range(-2.2, 2.2))
		_debris.append({
			"p": pos + Vector3(randf_range(-0.2, 0.2), randf_range(0.15, 0.7), randf_range(-0.2, 0.2)),
			"v": v,
			"r": Vector3(randf() * TAU, randf() * TAU, randf() * TAU),
			"rv": Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8)),
			"sz": randf_range(0.10, 0.20) * sc,
			"col": col * randf_range(0.85, 1.15),
			"t": 0.0,
			"dur": randf_range(0.45, 0.85),
		})


func spawn_slam_burst(center: Vector3, radius: float, rock_col: Color, dust_col: Color) -> void:
	var rock_n := mini(12, MAX_DEBRIS - _debris.size())
	for i in range(rock_n):
		var ang := (float(i) / maxf(float(rock_n), 1.0)) * TAU + randf_range(-0.20, 0.20)
		var dist := randf_range(0.6, 2.4)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var spawn_p := center + dir * dist + Vector3(0.0, randf_range(0.04, 0.14), 0.0)
		var vel := dir * randf_range(2.2, 4.6) + Vector3(0.0, randf_range(2.0, 3.8), 0.0)
		_debris.append({
			"p": spawn_p,
			"v": vel,
			"r": Vector3(randf() * TAU, randf() * TAU, randf() * TAU),
			"rv": Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0)),
			"col": rock_col,
			"t": 0.0,
			"dur": randf_range(0.32, 0.55),
			"sz": randf_range(0.09, 0.16),
		})

	var spark_n := mini(22, MAX_SPARKS - _sparks.size())
	for i in range(spark_n):
		var ang := (float(i) / maxf(float(spark_n), 1.0)) * TAU + randf_range(-0.14, 0.14)
		var dist := randf_range(0.8, radius * 0.45)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		_sparks.append({
			"p": center + dir * dist + Vector3(0.0, randf_range(0.08, 0.20), 0.0),
			"v": dir * randf_range(2.6, 5.2) + Vector3(0.0, randf_range(0.5, 1.4), 0.0),
			"col": dust_col,
			"t": 0.0,
			"dur": randf_range(0.24, 0.38),
			"sz": randf_range(0.65, 1.15),
			"grav": 4.5,
		})


func write_spark(sc: int, pos: Vector3, sz: float, col: Color, alpha: float) -> int:
	if sc >= MAX_SPARKS:
		return sc
	var off := sc * 16
	_sparks_buf[off] = sz; _sparks_buf[off + 1] = 0.0; _sparks_buf[off + 2] = 0.0; _sparks_buf[off + 3] = pos.x
	_sparks_buf[off + 4] = 0.0; _sparks_buf[off + 5] = sz; _sparks_buf[off + 6] = 0.0; _sparks_buf[off + 7] = pos.y
	_sparks_buf[off + 8] = 0.0; _sparks_buf[off + 9] = 0.0; _sparks_buf[off + 10] = sz; _sparks_buf[off + 11] = pos.z
	_sparks_buf[off + 12] = col.r; _sparks_buf[off + 13] = col.g; _sparks_buf[off + 14] = col.b; _sparks_buf[off + 15] = alpha
	return sc + 1


func step_debris(dt: float, height_fn: Callable) -> void:
	var dc := 0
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
		if p.y < gy + 0.05:
			p.y = gy + 0.05
			v.y = absf(v.y) * 0.35
			v.x *= 0.72; v.z *= 0.72
		d["p"] = p; d["v"] = v
		var r: Vector3 = d["r"] + (d["rv"] as Vector3) * dt
		d["r"] = r
		var fade := 1.0 - float(d["t"]) / float(d["dur"])
		var s := float(d["sz"]) * clampf(fade * 1.6, 0.05, 1.0)
		var bas := Basis.from_euler(r).scaled(Vector3(s, s, s))
		var off := dc * 16
		_debris_buf[off] = bas.x.x; _debris_buf[off + 1] = bas.y.x; _debris_buf[off + 2] = bas.z.x; _debris_buf[off + 3] = p.x
		_debris_buf[off + 4] = bas.x.y; _debris_buf[off + 5] = bas.y.y; _debris_buf[off + 6] = bas.z.y; _debris_buf[off + 7] = p.y
		_debris_buf[off + 8] = bas.x.z; _debris_buf[off + 9] = bas.y.z; _debris_buf[off + 10] = bas.z.z; _debris_buf[off + 11] = p.z
		var col: Color = d["col"]
		_debris_buf[off + 12] = col.r; _debris_buf[off + 13] = col.g; _debris_buf[off + 14] = col.b; _debris_buf[off + 15] = 1.0
		dc += 1
	_debris_mm.visible_instance_count = dc
	if dc > 0:
		_debris_mm.buffer = _debris_buf


func step_sparks_begin(dt: float) -> int:
	var sc := 0
	for i in range(_sparks.size() - 1, -1, -1):
		var sp := _sparks[i]
		sp["t"] = float(sp["t"]) + dt
		if float(sp["t"]) >= float(sp["dur"]):
			_sparks.remove_at(i)
			continue
		var v: Vector3 = sp["v"]
		v.y -= float(sp.get("grav", 9.5)) * dt
		var p: Vector3 = sp["p"] + v * dt
		sp["p"] = p; sp["v"] = v
		var fade := 1.0 - float(sp["t"]) / float(sp["dur"])
		var s := float(sp["sz"]) * fade
		sc = write_spark(sc, p, s, sp["col"] as Color, fade)
	return sc


func step_sparks_commit(sc: int) -> void:
	_sparks_mm.visible_instance_count = sc
	if sc > 0:
		_sparks_mm.buffer = _sparks_buf
