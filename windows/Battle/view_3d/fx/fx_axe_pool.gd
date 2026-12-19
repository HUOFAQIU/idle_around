class_name FxAxePool
extends RefCounted

const INITIAL_AXES := 32
const IMPACT_U := 0.42
const CHOP_DURATION := 0.22
const AXE_SHADER := preload("res://windows/Battle/shaders/axe_throw_3d.gdshader")
const CHOP_SHADER := preload("res://windows/Battle/shaders/axe_chop_3d.gdshader")
const DEFAULT_AXE_COLOR := Color(1.0, 0.72, 0.32, 1.0)
const HEX_FACES := [
	[0, 3, 2, 1],
	[4, 5, 6, 7],
	[0, 1, 5, 4],
	[1, 2, 6, 5],
	[2, 3, 7, 6],
	[3, 0, 4, 7],
]

var _axes_mm: MultiMesh
var _axes_mat: ShaderMaterial
var _axes_buf := PackedFloat32Array()
var _axes: Array[Dictionary] = []

var _chops_mm: MultiMesh
var _chops_mat: ShaderMaterial
var _chops_buf := PackedFloat32Array()
var _chops: Array[Dictionary] = []

var _side_toggle: float = 1.0


func init(owner: Node3D) -> void:
	_axes_mat = ShaderMaterial.new()
	_axes_mat.shader = AXE_SHADER
	_axes_mm = FxPoolUtil.create_mm_pool(
			owner, _make_axe_mesh(), INITIAL_AXES, _axes_mat, true
	)
	_axes_buf.resize(INITIAL_AXES * 20)

	var chop_quad := QuadMesh.new()
	chop_quad.size = Vector2(2.2, 2.2)
	_chops_mat = ShaderMaterial.new()
	_chops_mat.shader = CHOP_SHADER
	_chops_mm = FxPoolUtil.create_mm_pool(owner, chop_quad, INITIAL_AXES, _chops_mat, true)
	_chops_buf.resize(INITIAL_AXES * 20)


func clear() -> void:
	_axes.clear()
	_chops.clear()
	if _axes_mm != null:
		_axes_mm.visible_instance_count = 0
	if _chops_mm != null:
		_chops_mm.visible_instance_count = 0


func active_axe_count() -> int:
	return _axes.size()


func active_chop_count() -> int:
	return _chops.size()


func spawn(
		from_pos: Vector3,
		hit_pos: Vector3,
		cue: BattleCueDef,
		scale_mult: float = 1.0
) -> void:
	_side_toggle = -_side_toggle
	var delta := hit_pos - from_pos
	var horiz := Vector3(delta.x, 0.0, delta.z)
	var dist := horiz.length()
	var fwd := horiz / dist if dist > 0.001 else Vector3.BACK
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	var arc_width := clampf(dist * 0.16, 0.35, 1.35)
	var arc_height := clampf(dist * 0.08, 0.25, 0.75)
	var ctrl := (
			from_pos.lerp(hit_pos, 0.48)
			+ right * (_side_toggle * arc_width)
			+ Vector3.UP * arc_height
	)
	var bounce_vel := (
			(-fwd * 0.95 + right * (_side_toggle * 1.45)) * clampf(scale_mult, 0.85, 1.35)
	)
	var use_col := DEFAULT_AXE_COLOR if cue.color.is_equal_approx(Color.WHITE) else cue.color
	var rad_mult := clampf(cue.radius / 1.2, 0.70, 1.65)
	_axes.append({
		"from": from_pos,
		"ctrl": ctrl,
		"to": hit_pos,
		"yaw": atan2(fwd.x, fwd.z),
		"side": _side_toggle,
		"bounce_vel": bounce_vel,
		"col": use_col,
		"spark_col": cue.spark_color,
		"spark_count": cue.spark_count,
		"spark_speed": cue.spark_speed,
		"sc": clampf(scale_mult * rad_mult, 0.85, 1.85),
		"spin0": randf() * TAU,
		"t": 0.0,
		"dur": maxf(cue.duration, 0.14),
		"impacted": false,
		"trail_emitted": false,
	})


func step(
		dt: float,
		particles: FxParticlesPool = null,
		on_impact: Callable = Callable()
) -> void:
	_step_axes(dt, particles, on_impact)
	_step_chops(dt)


func _step_axes(
		dt: float,
		particles: FxParticlesPool,
		on_impact: Callable
) -> void:
	if _axes_mm == null:
		return
	_axes_buf = FxPoolUtil.ensure_mm_capacity(_axes_mm, _axes_buf, _axes.size(), 20)
	var count: int = 0
	for i in range(_axes.size() - 1, -1, -1):
		var axe := _axes[i]
		axe["t"] = float(axe["t"]) + dt
		var dur := float(axe["dur"])
		if float(axe["t"]) >= dur:
			_axes.remove_at(i)
			continue
		var u := clampf(float(axe["t"]) / dur, 0.0, 1.0)
		var state := _advance_axe_motion(axe, u, particles, on_impact)
		var col := axe["col"] as Color
		var custom := Color(
				u, float(state["trail"]), float(state["fade"]), float(axe["side"])
		)
		var xform := Transform3D(state["basis"] as Basis, state["pos"] as Vector3)
		_write_instance(_axes_buf, count, xform, col, custom)
		count += 1
	_axes_mm.visible_instance_count = count
	if count > 0:
		_axes_mm.buffer = _axes_buf


func _advance_axe_motion(
		axe: Dictionary,
		u: float,
		particles: FxParticlesPool,
		on_impact: Callable
) -> Dictionary:
	var side := float(axe["side"])
	var yaw := float(axe["yaw"])
	var base_sc := float(axe["sc"])
	var spin0 := float(axe["spin0"])
	var to_pos := axe["to"] as Vector3
	var pos := to_pos
	var spin := spin0
	var roll := side * 0.34
	var pitch: float = 0.22
	var sc := base_sc
	var trail_strength: float = 1.0
	var fade_alpha: float = 1.0

	if u <= IMPACT_U:
		var f := clampf(u / IMPACT_U, 0.0, 1.0)
		var pf := pow(f, 0.85)
		var inv := 1.0 - pf
		pos = (
				(axe["from"] as Vector3) * (inv * inv)
				+ (axe["ctrl"] as Vector3) * (2.0 * inv * pf)
				+ to_pos * (pf * pf)
		)
		if particles != null and f >= 0.45 and not bool(axe["trail_emitted"]):
			axe["trail_emitted"] = true
			particles.spawn_trail_dot(pos, (axe["col"] as Color) * 1.35)
		spin = spin0 + side * f * TAU * 2.2
		sc = base_sc * lerpf(0.75, 1.05, minf(f / 0.18, 1.0))
	if u >= IMPACT_U and not bool(axe["impacted"]):
		_trigger_axe_impact(axe, particles, on_impact)
	if u > IMPACT_U:
		var b := clampf((u - IMPACT_U) / (1.0 - IMPACT_U), 0.0, 1.0)
		var mb := maxf(0.0, (b - 0.10) / 0.90)
		var bounce_vel := axe["bounce_vel"] as Vector3
		pos = to_pos + bounce_vel * mb + Vector3(0.0, 1.35 * mb - 2.45 * mb * mb, 0.0)
		spin = spin0 + side * (TAU * 2.2 + mb * TAU * 1.15)
		roll = side * (0.34 + mb * 0.85)
		pitch = 0.22 + mb * 1.45
		sc = base_sc * lerpf(1.05, 0.62, mb)
		trail_strength = maxf(0.0, 1.0 - b * 4.5)
		fade_alpha = 1.0 - smoothstep(0.55, 1.0, b)

	var basis := (
			Basis(Vector3.UP, yaw)
			* Basis(Vector3.FORWARD, roll)
			* Basis(Vector3.RIGHT, pitch)
			* Basis(Vector3.UP, spin)
	).scaled(Vector3.ONE * sc)
	return {"basis": basis, "pos": pos, "trail": trail_strength, "fade": fade_alpha}


func _trigger_axe_impact(
		axe: Dictionary,
		particles: FxParticlesPool,
		on_impact: Callable
) -> void:
	axe["impacted"] = true
	var to_pos := axe["to"] as Vector3
	var col := axe["col"] as Color
	_chops.append({
		"p": to_pos + Vector3(0.0, 0.14, 0.0),
		"dir": float(axe["side"]),
		"tilt": randf_range(-0.18, 0.18),
		"sc": float(axe["sc"]) * 1.35,
		"col": col,
		"t": 0.0,
		"dur": CHOP_DURATION,
	})
	if particles != null:
		particles.spawn_sparks(
				to_pos,
				int(axe["spark_count"]),
				axe["spark_col"] as Color,
				float(axe["spark_speed"])
		)
	if on_impact.is_valid():
		on_impact.call(to_pos)


func _step_chops(dt: float) -> void:
	if _chops_mm == null:
		return
	_chops_buf = FxPoolUtil.ensure_mm_capacity(_chops_mm, _chops_buf, _chops.size(), 20)
	var count: int = 0
	for i in range(_chops.size() - 1, -1, -1):
		var ch := _chops[i]
		ch["t"] = float(ch["t"]) + dt
		var dur := float(ch["dur"])
		if float(ch["t"]) >= dur:
			_chops.remove_at(i)
			continue
		var u := clampf(float(ch["t"]) / dur, 0.0, 1.0)
		var custom := Color(u, float(ch["dir"]), float(ch["tilt"]), float(ch["sc"]))
		var xform := Transform3D(Basis.IDENTITY, ch["p"] as Vector3)
		_write_instance(_chops_buf, count, xform, ch["col"] as Color, custom)
		count += 1
	_chops_mm.visible_instance_count = count
	if count > 0:
		_chops_mm.buffer = _chops_buf


func _write_instance(
		buf: PackedFloat32Array,
		idx: int,
		xform: Transform3D,
		col: Color,
		custom: Color
) -> void:
	var off := idx * 20
	var b := xform.basis
	var o := xform.origin
	buf[off] = b.x.x
	buf[off + 1] = b.y.x
	buf[off + 2] = b.z.x
	buf[off + 3] = o.x
	buf[off + 4] = b.x.y
	buf[off + 5] = b.y.y
	buf[off + 6] = b.z.y
	buf[off + 7] = o.y
	buf[off + 8] = b.x.z
	buf[off + 9] = b.y.z
	buf[off + 10] = b.z.z
	buf[off + 11] = o.z
	buf[off + 12] = col.r
	buf[off + 13] = col.g
	buf[off + 14] = col.b
	buf[off + 15] = col.a
	buf[off + 16] = custom.r
	buf[off + 17] = custom.g
	buf[off + 18] = custom.b
	buf[off + 19] = custom.a


func _make_axe_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_spin_disc(st)
	_add_box(st, Vector3(-0.045, -0.04, -0.46), Vector3(0.045, 0.04, 0.36), 0.15)
	_add_box(st, Vector3(-0.22, -0.045, 0.12), Vector3(-0.04, 0.045, 0.26), 0.45)
	_add_axe_head(st)
	_add_axe_edge(st)
	return st.commit()


func _add_spin_disc(st: SurfaceTool) -> void:
	var r: float = 0.86
	var pts := [
		Vector3(-r, 0.0, -r),
		Vector3(r, 0.0, -r),
		Vector3(r, 0.0, r),
		Vector3(-r, 0.0, r),
	]
	var uvs := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
	st.set_uv2(Vector2(0.0, 0.0))
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[idx])
		st.add_vertex(pts[idx])


func _add_box(st: SurfaceTool, min_v: Vector3, max_v: Vector3, part_y: float) -> void:
	var corners: Array[Vector3] = [
		Vector3(min_v.x, min_v.y, min_v.z),
		Vector3(max_v.x, min_v.y, min_v.z),
		Vector3(max_v.x, min_v.y, max_v.z),
		Vector3(min_v.x, min_v.y, max_v.z),
		Vector3(min_v.x, max_v.y, min_v.z),
		Vector3(max_v.x, max_v.y, min_v.z),
		Vector3(max_v.x, max_v.y, max_v.z),
		Vector3(min_v.x, max_v.y, max_v.z),
	]
	_add_hex(st, corners, part_y)


func _add_axe_head(st: SurfaceTool) -> void:
	var corners: Array[Vector3] = [
		Vector3(0.04, -0.04, 0.09),
		Vector3(0.43, -0.02, -0.04),
		Vector3(0.43, -0.02, 0.43),
		Vector3(0.04, -0.04, 0.29),
		Vector3(0.04, 0.04, 0.09),
		Vector3(0.43, 0.02, -0.04),
		Vector3(0.43, 0.02, 0.43),
		Vector3(0.04, 0.04, 0.29),
	]
	_add_hex(st, corners, 0.55)


func _add_axe_edge(st: SurfaceTool) -> void:
	var upper: Array[Vector3] = [
		Vector3(0.42, -0.022, -0.06),
		Vector3(0.51, -0.005, -0.05),
		Vector3(0.55, -0.005, 0.20),
		Vector3(0.42, -0.022, 0.20),
		Vector3(0.42, 0.022, -0.06),
		Vector3(0.51, 0.005, -0.05),
		Vector3(0.55, 0.005, 0.20),
		Vector3(0.42, 0.022, 0.20),
	]
	var lower: Array[Vector3] = [
		Vector3(0.42, -0.022, 0.20),
		Vector3(0.55, -0.005, 0.20),
		Vector3(0.51, -0.005, 0.45),
		Vector3(0.42, -0.022, 0.45),
		Vector3(0.42, 0.022, 0.20),
		Vector3(0.55, 0.005, 0.20),
		Vector3(0.51, 0.005, 0.45),
		Vector3(0.42, 0.022, 0.45),
	]
	_add_hex(st, upper, 1.0)
	_add_hex(st, lower, 1.0)


func _add_hex(st: SurfaceTool, corners: Array[Vector3], part_y: float) -> void:
	st.set_uv(Vector2.ZERO)
	st.set_uv2(Vector2(1.0, part_y))
	for face in HEX_FACES:
		for idx in [face[0], face[1], face[2], face[0], face[2], face[3]]:
			st.add_vertex(corners[idx])
