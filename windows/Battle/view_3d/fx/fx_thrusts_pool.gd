class_name FxThrustsPool
extends RefCounted

const INITIAL_THRUSTS := 24
const DEFAULT_DURATION := 0.64
const THRUST_SHADER := preload("res://windows/Battle/shaders/trident_thrust_3d.gdshader")
const DEFAULT_THRUST_COLOR := Color(0.36, 0.88, 1.0, 1.0)
const PURE_WHITE := Color(1.0, 1.0, 1.0, 1.0)

var _thrusts_mm: MultiMesh
var _thrusts_mat: ShaderMaterial
var _thrusts_buf := PackedFloat32Array()
var _thrusts: Array[Dictionary] = []


func init(owner: Node3D) -> void:
	_thrusts_mat = ShaderMaterial.new()
	_thrusts_mat.shader = THRUST_SHADER
	_thrusts_mm = FxPoolUtil.create_mm_pool(owner, _make_thrust_mesh(), INITIAL_THRUSTS, _thrusts_mat, true, true)
	_thrusts_buf.resize(INITIAL_THRUSTS * 20)


func _make_thrust_mesh() -> ArrayMesh:
	# invariant: 刃面和冰晶共用一次绘制。UV 标记沿途位置，UV2 记录晶体大小和切面亮度。
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_uv2(Vector2.ZERO)
	for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		mesh.set_uv(uv)
		mesh.add_vertex(Vector3(uv.x - 0.5, 0.0, uv.y - 0.5))
	var rim := [Vector3.LEFT, Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK]
	var rng := RandomNumberGenerator.new()
	rng.seed = 417
	for lane in range(-1, 2):
		for row in range(6):
			var along := (row + rng.randf_range(0.25, 0.95)) / 6.0
			var across := 0.5 + lane * 0.26 + rng.randf_range(-0.10, 0.10)
			mesh.set_uv(Vector2(across, along * (1.0 - absf(lane) * 0.15)))
			var size := rng.randf_range(0.08, 0.18)
			var tip := Vector3(rng.randf_range(-0.7, 0.7), 2.1, rng.randf_range(1.4, 2.7))
			for i in range(4):
				mesh.set_uv2(Vector2(size, [0.42, 0.05, 0.22, 1.0][i]))
				mesh.add_vertex(rim[i])
				mesh.add_vertex(rim[(i + 1) % 4])
				mesh.add_vertex(tip)
	return mesh.commit()


func get_material() -> ShaderMaterial:
	return _thrusts_mat


func clear() -> void:
	_thrusts.clear()
	if _thrusts_mm != null:
		_thrusts_mm.visible_instance_count = 0


func spawn(
	from_pos: Vector3,
	to_pos: Vector3,
	width: float = 2.1,
	col: Color = DEFAULT_THRUST_COLOR,
	dur: float = DEFAULT_DURATION,
	override_length: float = 0.0
) -> void:
	var delta := to_pos - from_pos
	delta.y = 0.0
	var dist := delta.length()
	var dir := delta / dist if dist > 0.001 else Vector3(0.0, 0.0, 1.0)
	var length := override_length if override_length > 0.1 else clampf(dist + 1.05, 2.6, 14.0)
	var use_col := DEFAULT_THRUST_COLOR if col.is_equal_approx(PURE_WHITE) else col
	var use_w := clampf(width, 0.9, 5.0)
	var mid := Vector3(from_pos.x, from_pos.y + 0.72, from_pos.z) + dir * (length * 0.5 + 0.25)
	var right := Vector3(-dir.z, 0.0, dir.x)
	_thrusts.append({
		"mid": mid,
		"right": right * use_w,
		"fwd": dir * length,
		"aspect": length / maxf(use_w, 0.1),
		"col": use_col,
		"t": 0.0,
		"dur": maxf(dur, 0.08),
	})


func step(dt: float) -> void:
	if _thrusts_mm == null:
		return
	_thrusts_buf = FxPoolUtil.ensure_mm_capacity(_thrusts_mm, _thrusts_buf, _thrusts.size(), 20)
	var count := 0
	for i in range(_thrusts.size() - 1, -1, -1):
		var item := _thrusts[i]
		item["t"] = float(item["t"]) + dt
		var dur := float(item["dur"])
		if float(item["t"]) >= dur:
			_thrusts.remove_at(i)
			continue
		var u := clampf(float(item["t"]) / dur, 0.0, 1.0)
		var mid: Vector3 = item["mid"]
		var rx: Vector3 = item["right"]
		var fz: Vector3 = item["fwd"]
		var col: Color = item["col"]
		var off := count * 20
		_thrusts_buf[off] = rx.x; _thrusts_buf[off + 1] = 0.0; _thrusts_buf[off + 2] = fz.x; _thrusts_buf[off + 3] = mid.x
		_thrusts_buf[off + 4] = 0.0; _thrusts_buf[off + 5] = 1.0; _thrusts_buf[off + 6] = 0.0; _thrusts_buf[off + 7] = mid.y
		_thrusts_buf[off + 8] = rx.z; _thrusts_buf[off + 9] = 0.0; _thrusts_buf[off + 10] = fz.z; _thrusts_buf[off + 11] = mid.z
		_thrusts_buf[off + 12] = col.r
		_thrusts_buf[off + 13] = col.g
		_thrusts_buf[off + 14] = col.b
		_thrusts_buf[off + 15] = col.a
		_thrusts_buf[off + 16] = u
		_thrusts_buf[off + 17] = float(item["aspect"])
		_thrusts_buf[off + 18] = 0.0
		_thrusts_buf[off + 19] = 0.0
		count += 1
	_thrusts_mm.visible_instance_count = count
	if count > 0:
		_thrusts_mm.buffer = _thrusts_buf
