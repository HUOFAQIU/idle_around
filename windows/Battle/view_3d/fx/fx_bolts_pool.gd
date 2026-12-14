class_name FxBoltsPool
extends RefCounted

const INITIAL_BOLTS := 48
const DEFAULT_BOLT_COLOR := Color(0.22, 0.47, 1.0)
const DEFAULT_DURATION := 0.26
const BOLT_SHADER := preload("res://windows/Battle/shaders/lightning_3d.gdshader")

var _bolts_mm: MultiMesh
var _bolts: Array[Dictionary] = []


func init(owner: Node3D) -> void:
	var material := ShaderMaterial.new()
	material.shader = BOLT_SHADER
	_bolts_mm = FxPoolUtil.create_mm_pool(owner, QuadMesh.new(), INITIAL_BOLTS, material, true, true)


func clear() -> void:
	_bolts.clear()
	if _bolts_mm != null:
		_bolts_mm.visible_instance_count = 0


func spawn(a: Vector3, b: Vector3, col: Color, dur: float) -> void:
	var delta := b - a
	# invariant: 每条闪电只用一个实例，局部 -Z 轴给出完整起终点差。
	var up := Vector3.FORWARD if absf(delta.normalized().y) > 0.98 else Vector3.UP
	var basis := Basis.looking_at(delta, up).scaled_local(Vector3(1.0, 1.0, delta.length()))
	_bolts.append({
		"transform": Transform3D(basis, (a + b) * 0.5),
		"col": col,
		"seed": randf(),
		"t": 0.0,
		"dur": maxf(dur, 0.04),
	})


func step(dt: float) -> void:
	if _bolts_mm == null:
		return
	if _bolts.size() > _bolts_mm.instance_count:
		_bolts_mm.instance_count = _bolts.size() * 2
	var count: int = 0
	for i in range(_bolts.size() - 1, -1, -1):
		var bolt := _bolts[i]
		bolt["t"] = float(bolt["t"]) + dt
		var u := float(bolt["t"]) / float(bolt["dur"])
		if u >= 1.0:
			_bolts.remove_at(i)
			continue
		_bolts_mm.set_instance_transform(count, bolt["transform"])
		_bolts_mm.set_instance_color(count, bolt["col"])
		_bolts_mm.set_instance_custom_data(
				count,
				Color(u, float(bolt["seed"]), floorf(float(bolt["t"]) / 0.045), 0.0)
		)
		count += 1
	_bolts_mm.visible_instance_count = count
