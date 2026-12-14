class_name BattleUnitBatchRenderer
extends RefCounted

const STRIDE: int = 16

var _owner: Node3D
var _material: ShaderMaterial
var _key_to_id: Dictionary = {}
var _mm_list: Array[MultiMesh] = []
var _buf_list: Array[PackedFloat32Array] = []
var _cap_list: PackedInt32Array = PackedInt32Array()
var _cnt_list: PackedInt32Array = PackedInt32Array()


func init(owner: Node3D, unit_material: ShaderMaterial) -> void:
	_owner = owner
	_material = unit_material
	_key_to_id.clear()
	_mm_list.clear()
	_buf_list.clear()
	_cap_list.clear()
	_cnt_list.clear()


func has_batch(key: String) -> bool:
	return _key_to_id.has(key)


func get_batch_id(key: String) -> int:
	return int(_key_to_id.get(key, -1))


func register_batch(
		key: String,
		mesh: Mesh,
		capacity: int,
		anim_config: UnitAnimConfig = null
) -> int:
	if mesh == null:
		return -1
	if _key_to_id.has(key):
		return int(_key_to_id[key])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Batch_" + key
	mmi.multimesh = mm
	var surface_mat := (
			mesh.surface_get_material(0) as StandardMaterial3D
			if mesh.get_surface_count() > 0
			else null
	)
	var albedo_tex: Texture2D = surface_mat.albedo_texture if surface_mat != null else null
	if _material != null and (anim_config != null or albedo_tex != null):
		var batch_mat := _material.duplicate() as ShaderMaterial
		if anim_config != null:
			anim_config.apply_to_material(batch_mat)
		if albedo_tex != null:
			batch_mat.set_shader_parameter("u_albedo_tex", albedo_tex)
			batch_mat.set_shader_parameter("u_use_albedo_tex", true)
		mmi.material_override = batch_mat
	else:
		mmi.material_override = _material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mmi.extra_cull_margin = 16384.0
	_owner.add_child(mmi)

	var buf := PackedFloat32Array()
	buf.resize(capacity * STRIDE)
	var batch_id := _mm_list.size()
	_key_to_id[key] = batch_id
	_mm_list.append(mm)
	_buf_list.append(buf)
	_cap_list.append(capacity)
	_cnt_list.append(0)
	return batch_id


func begin_frame() -> void:
	_cnt_list.fill(0)


func push_unit(
		key: String,
		pos: Vector3,
		yaw: float,
		scale_val: float,
		anim_phase: float,
		swing: float,
		flash: float,
		move_blend: float
) -> void:
	var batch_id := int(_key_to_id.get(key, -1))
	if batch_id < 0:
		return
	push_unit_fast(
			batch_id,
			pos.x,
			pos.y,
			pos.z,
			yaw,
			scale_val,
			anim_phase,
			swing,
			flash,
			move_blend
	)


func push_unit_fast(
		batch_id: int,
		px: float,
		py: float,
		pz: float,
		yaw: float,
		scale_val: float,
		anim_phase: float,
		swing: float,
		flash: float,
		move_blend: float
) -> void:
	if batch_id < 0 or batch_id >= _cnt_list.size():
		return
	var cnt := _cnt_list[batch_id]
	if cnt >= _cap_list[batch_id]:
		_grow_batch(batch_id)

	var buf := _buf_list[batch_id]
	var cy := cos(yaw) * scale_val
	var sy := sin(yaw) * scale_val
	var off := cnt * STRIDE

	# invariant: buf[off+0..11] 是 3x4 变换基与平移
	buf[off + 0] = cy
	buf[off + 1] = 0.0
	buf[off + 2] = sy
	buf[off + 3] = px
	buf[off + 4] = 0.0
	buf[off + 5] = scale_val
	buf[off + 6] = 0.0
	buf[off + 7] = py
	buf[off + 8] = -sy
	buf[off + 9] = 0.0
	buf[off + 10] = cy
	buf[off + 11] = pz
	# invariant: buf[off+12..15] 对应 shader INSTANCE_CUSTOM
	buf[off + 12] = anim_phase
	buf[off + 13] = swing
	buf[off + 14] = flash
	buf[off + 15] = move_blend

	_cnt_list[batch_id] = cnt + 1


func flush() -> void:
	for i in _mm_list.size():
		var cnt := _cnt_list[i]
		var mm := _mm_list[i]
		mm.visible_instance_count = cnt
		if cnt > 0:
			mm.buffer = _buf_list[i]


func get_total_visible_units() -> int:
	var total: int = 0
	for i in _cnt_list.size():
		total += _cnt_list[i]
	return total


func _grow_batch(batch_id: int) -> void:
	var new_cap := maxi(_cap_list[batch_id] * 2, 16)
	var mm := _mm_list[batch_id]
	var buf := _buf_list[batch_id]
	mm.instance_count = new_cap
	buf.resize(new_cap * STRIDE)
	_cap_list[batch_id] = new_cap
	_buf_list[batch_id] = buf
