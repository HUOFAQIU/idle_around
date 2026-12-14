class_name FxPoolUtil
extends RefCounted


static func create_mm_pool(
		owner: Node3D,
		mesh: Mesh,
		max_instances: int,
		material: Material,
		use_colors: bool = true,
		use_custom_data: bool = false
) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = use_custom_data
	mm.mesh = mesh
	mm.instance_count = max_instances
	mm.visible_instance_count = 0

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 16384.0
	owner.add_child(mmi)
	return mm


static func ensure_mm_capacity(
		mm: MultiMesh,
		buf: PackedFloat32Array,
		needed: int,
		stride: int
) -> PackedFloat32Array:
	if mm == null or needed <= mm.instance_count:
		return buf
	var new_cap := maxi(mm.instance_count, 16)
	while new_cap < needed:
		new_cap *= 2
	mm.instance_count = new_cap
	buf.resize(new_cap * stride)
	return buf
