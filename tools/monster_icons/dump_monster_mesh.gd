extends SceneTree


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("用法: -- <out_json> <monster_id> [monster_id...]")
		quit(1)
		return
	var out_path := args[0]
	var out := {}
	for i in range(1, args.size()):
		var nm := args[i]
		var res_path := "res://base_mods/core/monsters/%s/%s.res" % [nm, nm]
		if not ResourceLoader.exists(res_path):
			push_warning("跳过缺失模型：%s" % res_path)
			continue
		var mesh := load(res_path) as ArrayMesh
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		out[nm] = _extract_surface(mesh)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		push_error("无法写入：%s" % out_path)
		quit(1)
		return
	f.store_string(JSON.stringify(out))
	f.close()
	quit(0)


func _extract_surface(mesh: ArrayMesh) -> Dictionary:
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var idx: Variant = arr[Mesh.ARRAY_INDEX]
	var v_list: Array[Array] = []
	var n_list: Array[Array] = []
	var c_list: Array[Array] = []
	if idx is PackedInt32Array and (idx as PackedInt32Array).size() > 0:
		for k in (idx as PackedInt32Array):
			v_list.append([verts[k].x, verts[k].y, verts[k].z])
			n_list.append([norms[k].x, norms[k].y, norms[k].z])
			c_list.append([cols[k].r, cols[k].g, cols[k].b, cols[k].a])
	else:
		for i in verts.size():
			v_list.append([verts[i].x, verts[i].y, verts[i].z])
			n_list.append([norms[i].x, norms[i].y, norms[i].z])
			c_list.append([cols[i].r, cols[i].g, cols[i].b, cols[i].a])
	return {"verts": v_list, "norms": n_list, "cols": c_list}
