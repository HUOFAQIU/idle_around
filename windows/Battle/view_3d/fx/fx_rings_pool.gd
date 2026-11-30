class_name FxRingsPool
extends RefCounted

const MAX_RINGS := 48
const RING_SHADER: Shader = preload("res://windows/Battle/shaders/fx_ring_3d.gdshader")

var _rings_mm: MultiMesh
var _rings_buf := PackedFloat32Array()
var _rings: Array[Dictionary] = []


func init(owner: Node3D) -> void:
	var ring_m := PlaneMesh.new()
	ring_m.size = Vector2(2.0, 2.0)
	var rmat := ShaderMaterial.new()
	rmat.shader = RING_SHADER
	_rings_mm = FxPoolUtil.create_mm_pool(owner, ring_m, MAX_RINGS, rmat, true, true)
	_rings_buf.resize(MAX_RINGS * 20)


func clear() -> void:
	_rings.clear()
	if _rings_mm != null:
		_rings_mm.visible_instance_count = 0


func spawn(
	pos: Vector3,
	col: Color,
	radius: float = 1.2,
	dur: float = 0.36,
	width: float = 0.16,
	rise_y: float = 0.0
) -> void:
	if _rings.size() >= MAX_RINGS:
		_rings.remove_at(0)
	_rings.append({
		"p": Vector3(pos.x, pos.y + 0.08, pos.z),
		"col": col,
		"rad": maxf(radius, 0.35),
		"t": 0.0,
		"dur": maxf(dur, 0.08),
		"w": width,
		"rise": rise_y,
	})


func step(dt: float) -> void:
	var rc := 0
	for i in range(_rings.size() - 1, -1, -1):
		var rg := _rings[i]
		rg["t"] = float(rg["t"]) + dt
		if float(rg["t"]) >= float(rg["dur"]):
			_rings.remove_at(i)
			continue
		var p: Vector3 = rg["p"]
		var rad := float(rg["rad"])
		var u := clampf(float(rg["t"]) / float(rg["dur"]), 0.0, 1.0)
		var off := rc * 20
		_rings_buf[off] = rad; _rings_buf[off + 1] = 0.0; _rings_buf[off + 2] = 0.0; _rings_buf[off + 3] = p.x
		_rings_buf[off + 4] = 0.0; _rings_buf[off + 5] = 1.0; _rings_buf[off + 6] = 0.0; _rings_buf[off + 7] = p.y
		_rings_buf[off + 8] = 0.0; _rings_buf[off + 9] = 0.0; _rings_buf[off + 10] = rad; _rings_buf[off + 11] = p.z
		var col: Color = rg["col"]
		_rings_buf[off + 12] = col.r; _rings_buf[off + 13] = col.g; _rings_buf[off + 14] = col.b; _rings_buf[off + 15] = col.a
		_rings_buf[off + 16] = u; _rings_buf[off + 17] = float(rg["w"]); _rings_buf[off + 18] = float(rg["rise"]); _rings_buf[off + 19] = 0.0
		rc += 1
	_rings_mm.visible_instance_count = rc
	if rc > 0:
		_rings_mm.buffer = _rings_buf
