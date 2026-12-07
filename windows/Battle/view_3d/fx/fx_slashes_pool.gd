class_name FxSlashesPool
extends RefCounted

const INITIAL_SLASHES := 32
const SLASH_DURATION := 0.26
const SLASH_SHADER := preload("res://windows/Battle/shaders/claw_slash_3d.gdshader")
const DEFAULT_SLASH_COLOR := Color(1.0, 0.78, 0.38, 1.0)
const PURE_WHITE := Color(1.0, 1.0, 1.0, 1.0)

var _slashes_mm: MultiMesh
var _slashes_mat: ShaderMaterial
var _slashes_buf := PackedFloat32Array()
var _slashes: Array[Dictionary] = []


func init(owner: Node3D) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_slashes_mat = ShaderMaterial.new()
	_slashes_mat.shader = SLASH_SHADER
	_slashes_mm = FxPoolUtil.create_mm_pool(owner, quad, INITIAL_SLASHES, _slashes_mat, true, true)
	_slashes_buf.resize(INITIAL_SLASHES * 20)


func get_material() -> ShaderMaterial:
	return _slashes_mat


func clear() -> void:
	_slashes.clear()
	if _slashes_mm != null:
		_slashes_mm.visible_instance_count = 0


func spawn(
	pos: Vector3,
	direction: float = 1.0,
	scale: float = 1.65,
	col: Color = DEFAULT_SLASH_COLOR
) -> void:
	var dir := -1.0 if direction < 0.0 else 1.0
	var use_col := DEFAULT_SLASH_COLOR if col.is_equal_approx(PURE_WHITE) else col
	_slashes.append({
		"p": pos + Vector3(0.0, 0.16, 0.0),
		"dir": dir,
		"tilt": randf_range(-0.22, 0.22),
		"sc": scale * 0.72,
		"col": use_col,
		"t": 0.0,
		"dur": SLASH_DURATION,
	})


func step(dt: float) -> void:
	if _slashes_mm == null:
		return
	_slashes_buf = FxPoolUtil.ensure_mm_capacity(_slashes_mm, _slashes_buf, _slashes.size(), 20)
	var clc := 0
	for i in range(_slashes.size() - 1, -1, -1):
		var sl := _slashes[i]
		sl["t"] = float(sl["t"]) + dt
		var dur := float(sl["dur"])
		if float(sl["t"]) >= dur:
			_slashes.remove_at(i)
			continue
		var u := clampf(float(sl["t"]) / dur, 0.0, 1.0)
		var p: Vector3 = sl["p"]
		var col: Color = sl["col"]
		var off := clc * 20
		_slashes_buf[off] = 1.0; _slashes_buf[off + 1] = 0.0; _slashes_buf[off + 2] = 0.0; _slashes_buf[off + 3] = p.x
		_slashes_buf[off + 4] = 0.0; _slashes_buf[off + 5] = 1.0; _slashes_buf[off + 6] = 0.0; _slashes_buf[off + 7] = p.y
		_slashes_buf[off + 8] = 0.0; _slashes_buf[off + 9] = 0.0; _slashes_buf[off + 10] = 1.0; _slashes_buf[off + 11] = p.z
		_slashes_buf[off + 12] = col.r
		_slashes_buf[off + 13] = col.g
		_slashes_buf[off + 14] = col.b
		_slashes_buf[off + 15] = col.a
		_slashes_buf[off + 16] = u
		_slashes_buf[off + 17] = float(sl["dir"])
		_slashes_buf[off + 18] = float(sl["tilt"])
		_slashes_buf[off + 19] = float(sl["sc"])
		clc += 1
	_slashes_mm.visible_instance_count = clc
	if clc > 0:
		_slashes_mm.buffer = _slashes_buf
