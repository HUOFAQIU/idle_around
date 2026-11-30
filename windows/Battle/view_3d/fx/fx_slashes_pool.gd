class_name FxSlashesPool
extends RefCounted

const MAX_SLASHES := 32
const SLASH_DURATION := 0.24
const CLAW_SLASH_SHADER: Shader = preload("res://windows/Battle/shaders/claw_slash_3d.gdshader")

var _slashes_mm: MultiMesh
var _slashes_buf := PackedFloat32Array()
var _slashes: Array[Dictionary] = []


func init(owner: Node3D) -> void:
	var slash_q := QuadMesh.new()
	slash_q.size = Vector2.ONE
	var clmat := ShaderMaterial.new()
	clmat.shader = CLAW_SLASH_SHADER
	_slashes_mm = FxPoolUtil.create_mm_pool(owner, slash_q, MAX_SLASHES, clmat, false, true)
	_slashes_buf.resize(MAX_SLASHES * 16)


func clear() -> void:
	_slashes.clear()
	if _slashes_mm != null:
		_slashes_mm.visible_instance_count = 0


func spawn(pos: Vector3, direction: float = 1.0, scale: float = 1.65) -> void:
	if _slashes.size() >= MAX_SLASHES:
		_slashes.remove_at(0)
	_slashes.append({
		"p": pos,
		"dir": -1.0 if direction < 0.0 else 1.0,
		"tilt": randf_range(-0.14, 0.14),
		"sc": scale,
		"t": 0.0,
		"dur": SLASH_DURATION,
	})


func step(dt: float) -> void:
	var clc := 0
	for i in range(_slashes.size() - 1, -1, -1):
		var sl := _slashes[i]
		sl["t"] = float(sl["t"]) + dt
		if float(sl["t"]) >= float(sl["dur"]):
			_slashes.remove_at(i)
			continue
		var p: Vector3 = sl["p"]
		var u := clampf(float(sl["t"]) / float(sl["dur"]), 0.0, 1.0)
		var off := clc * 16
		_slashes_buf[off] = 1.0; _slashes_buf[off + 1] = 0.0; _slashes_buf[off + 2] = 0.0; _slashes_buf[off + 3] = p.x
		_slashes_buf[off + 4] = 0.0; _slashes_buf[off + 5] = 1.0; _slashes_buf[off + 6] = 0.0; _slashes_buf[off + 7] = p.y
		_slashes_buf[off + 8] = 0.0; _slashes_buf[off + 9] = 0.0; _slashes_buf[off + 10] = 1.0; _slashes_buf[off + 11] = p.z
		_slashes_buf[off + 12] = u; _slashes_buf[off + 13] = float(sl["dir"]); _slashes_buf[off + 14] = float(sl["tilt"]); _slashes_buf[off + 15] = float(sl["sc"])
		clc += 1
	_slashes_mm.visible_instance_count = clc
	if clc > 0:
		_slashes_mm.buffer = _slashes_buf
