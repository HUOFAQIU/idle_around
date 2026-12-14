class_name FxProjectilesPool
extends RefCounted

const INITIAL_PROJECTILES := 96

var _proj_mm: MultiMesh
var _proj_buf := PackedFloat32Array()
var _trail_tick: int = 0


func init(owner: Node3D) -> void:
	var proj_box := BoxMesh.new()
	proj_box.size = Vector3(0.09, 0.09, 0.72)
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.vertex_color_use_as_albedo = true
	_proj_mm = FxPoolUtil.create_mm_pool(owner, proj_box, INITIAL_PROJECTILES, pmat, true, false)
	_proj_buf.resize(INITIAL_PROJECTILES * 16)


func clear() -> void:
	if _proj_mm != null:
		_proj_mm.visible_instance_count = 0


func sync(
		nodes: Array[SoulProjectile],
		to_3d_fn: Callable,
		particles: FxParticlesPool = null
) -> void:
	if _proj_mm == null:
		return
	_proj_buf = FxPoolUtil.ensure_mm_capacity(_proj_mm, _proj_buf, nodes.size(), 16)
	_trail_tick += 1
	var emit_trail := particles != null and (_trail_tick % 2 == 0)
	var pc: int = 0
	for node in nodes:
		if not node is SoulProjectile:
			continue
		var proj := node as SoulProjectile
		if not proj.is_active():
			continue
		var pos3: Vector3 = to_3d_fn.call(proj.position)
		pos3.y += 0.65
		var dir2 := Vector2.from_angle(proj.rotation - PI * 0.5)
		var yaw := atan2(dir2.x, dir2.y)
		var cy := cos(yaw)
		var sy := sin(yaw)
		var off := pc * 16
		_proj_buf[off] = cy
		_proj_buf[off + 1] = 0.0
		_proj_buf[off + 2] = sy
		_proj_buf[off + 3] = pos3.x
		_proj_buf[off + 4] = 0.0
		_proj_buf[off + 5] = 1.0
		_proj_buf[off + 6] = 0.0
		_proj_buf[off + 7] = pos3.y
		_proj_buf[off + 8] = -sy
		_proj_buf[off + 9] = 0.0
		_proj_buf[off + 10] = cy
		_proj_buf[off + 11] = pos3.z
		var col := proj.modulate
		_proj_buf[off + 12] = col.r * 1.8
		_proj_buf[off + 13] = col.g * 1.8
		_proj_buf[off + 14] = col.b * 1.8
		_proj_buf[off + 15] = 1.0
		if emit_trail:
			particles.spawn_trail_dot(pos3, col * 1.6)
		pc += 1
	_proj_mm.visible_instance_count = pc
	if pc > 0:
		_proj_mm.buffer = _proj_buf
