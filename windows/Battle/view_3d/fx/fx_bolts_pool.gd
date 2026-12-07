class_name FxBoltsPool
extends RefCounted

const INITIAL_BOLTS := 256
const DEFAULT_BOLT_COLOR := Color(0.55, 0.90, 2.2)

var _bolts_mm: MultiMesh
var _bolts_buf := PackedFloat32Array()
var _bolts: Array[Dictionary] = []


func init(owner: Node3D) -> void:
	var bolt_box := BoxMesh.new()
	bolt_box.size = Vector3.ONE
	var blmat := StandardMaterial3D.new()
	blmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	blmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	blmat.vertex_color_use_as_albedo = true
	_bolts_mm = FxPoolUtil.create_mm_pool(owner, bolt_box, INITIAL_BOLTS, blmat, true, false)
	_bolts_buf.resize(INITIAL_BOLTS * 16)


func clear() -> void:
	_bolts.clear()
	if _bolts_mm != null:
		_bolts_mm.visible_instance_count = 0


func spawn(
	a: Vector3,
	b: Vector3,
	col: Color = DEFAULT_BOLT_COLOR,
	dur: float = 1.0,
	width: float = 0.09,
	segs: int = 6
) -> void:
	var n := maxi(segs, 1)
	var dist := a.distance_to(b)
	var jit_xz := minf(0.35, maxf(dist * 0.12, 0.08))
	var jit_y := minf(0.30, maxf(dist * 0.10, 0.06))
	var prev := a
	for i in range(1, n + 1):
		var cur := b if i == n else (a.lerp(b, float(i) / float(n)) + Vector3(
			randf_range(-jit_xz, jit_xz),
			randf_range(-jit_y, jit_y),
			randf_range(-jit_xz, jit_xz)
		))
		_bolts.append({
			"a": prev,
			"b": cur,
			"col": col,
			"t": 0.0,
			"dur": maxf(dur, 0.04),
			"w": width,
		})
		prev = cur


func step(dt: float) -> void:
	if _bolts_mm == null:
		return
	_bolts_buf = FxPoolUtil.ensure_mm_capacity(_bolts_mm, _bolts_buf, _bolts.size(), 16)
	var bc := 0
	for i in range(_bolts.size() - 1, -1, -1):
		var bt := _bolts[i]
		bt["t"] = float(bt["t"]) + dt
		var dur := float(bt["dur"])
		if float(bt["t"]) >= dur:
			_bolts.remove_at(i)
			continue
		var pa: Vector3 = bt["a"]
		var pb: Vector3 = bt["b"]
		var d := pb - pa
		var length := maxf(d.length(), 0.01)
		var dn := d / length
		var up_v := Vector3.FORWARD if absf(dn.y) > 0.98 else Vector3.UP
		var u := clampf(float(bt["t"]) / dur, 0.0, 1.0)
		var fade := 1.0 if u < 0.12 else pow(1.0 - (u - 0.12) / 0.88, 1.6)
		var w := float(bt["w"]) * lerpf(0.18, 1.0, fade)
		var bas := Basis.looking_at(dn, up_v).scaled_local(Vector3(w, w, length))
		var mid := (pa + pb) * 0.5
		var off := bc * 16
		_bolts_buf[off] = bas.x.x; _bolts_buf[off + 1] = bas.y.x; _bolts_buf[off + 2] = bas.z.x; _bolts_buf[off + 3] = mid.x
		_bolts_buf[off + 4] = bas.x.y; _bolts_buf[off + 5] = bas.y.y; _bolts_buf[off + 6] = bas.z.y; _bolts_buf[off + 7] = mid.y
		_bolts_buf[off + 8] = bas.x.z; _bolts_buf[off + 9] = bas.y.z; _bolts_buf[off + 10] = bas.z.z; _bolts_buf[off + 11] = mid.z
		var col: Color = bt["col"]
		_bolts_buf[off + 12] = col.r * fade; _bolts_buf[off + 13] = col.g * fade; _bolts_buf[off + 14] = col.b * fade; _bolts_buf[off + 15] = col.a * fade
		bc += 1
	_bolts_mm.visible_instance_count = bc
	if bc > 0:
		_bolts_mm.buffer = _bolts_buf
