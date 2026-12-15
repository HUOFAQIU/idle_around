@tool
extends RefCounted

const VESSELS_DIR: String = "res://base_mods/core/vessels"
const MOD_JSON_PATH: String = "res://base_mods/core/mod.json"
const DEFAULT_ICON_PATH: String = "res://assets/textures/soul_medium.png"


static func scan_vessels() -> Array[Dictionary]:
	var registered := _read_registered_vessel_ids()
	var results: Array[Dictionary] = []
	var dir := DirAccess.open(VESSELS_DIR)
	if dir == null:
		return results
	dir.list_dir_begin()
	var folder := dir.get_next()
	while not folder.is_empty():
		if not folder.begins_with(".") and dir.current_is_dir():
			var vessel_path := "%s/%s/%s_vessel.tres" % [VESSELS_DIR, folder, folder]
			if ResourceLoader.exists(vessel_path):
				var res := ResourceLoader.load(vessel_path) as SoulVesselData
				if res != null:
					var vessel_id := "%s_vessel" % folder
					results.append({
						"id": vessel_id,
						"folder": folder,
						"path": vessel_path,
						"vessel": res,
						"registered": registered.has(vessel_id),
					})
		folder = dir.get_next()
	dir.list_dir_end()
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["folder"]) < String(b["folder"]))
	return results


static func create_new_vessel(
		folder_name: String,
		display_name: String,
		vessel_kind: String,
		outer_size: Vector2i,
		inner_size: Vector2i
) -> Dictionary:
	var clean_id := folder_name.strip_edges().to_lower()
	if clean_id.is_empty():
		return {"ok": false, "error": "魂器目录 ID 不能为空"}
	var id_regex := RegEx.new()
	id_regex.compile("^[a-z][a-z0-9_]{1,48}$")
	if id_regex.search(clean_id) == null:
		return {"ok": false, "error": "ID 必须为小写 snake_case（如 tong_ti_deng）"}

	var dir_path := "%s/%s" % [VESSELS_DIR, clean_id]
	var vessel_path := "%s/%s_vessel.tres" % [dir_path, clean_id]
	if ResourceLoader.exists(vessel_path):
		return {"ok": false, "error": "已存在同名魂器：%s" % vessel_path}

	var abs_dir := ProjectSettings.globalize_path(dir_path)
	var mk_err := DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK:
		return {"ok": false, "error": "无法创建目录：%s（%d）" % [dir_path, mk_err]}

	var vessel := SoulVesselData.new()
	vessel.item_name = (
			display_name.strip_edges()
			if not display_name.strip_edges().is_empty()
			else clean_id
	)
	vessel.category = "VESSEL"
	vessel.vessel_kind = vessel_kind if vessel_kind == "TOOL" else "COMBAT"
	vessel.columns = maxi(outer_size.x, 1)
	vessel.rows = maxi(outer_size.y, 1)
	vessel.container_columns = maxi(inner_size.x, 1)
	vessel.container_rows = maxi(inner_size.y, 1)

	vessel.stat_bonuses = {
		SoulAttrKeys.DAMAGE: 10.0,
	}
	vessel.tooltip_blocks = Array(["- 魂器内的魂灵伤害 +10"], TYPE_STRING, &"", null)

	if ResourceLoader.exists(DEFAULT_ICON_PATH):
		vessel.icon = ResourceLoader.load(DEFAULT_ICON_PATH) as Texture2D

	var save_err := ResourceSaver.save(vessel, vessel_path)
	if save_err != OK:
		return {"ok": false, "error": "保存魂器失败：%s（%d）" % [vessel_path, save_err]}

	return {
		"ok": true,
		"folder": clean_id,
		"id": "%s_vessel" % clean_id,
		"path": vessel_path,
		"vessel": ResourceLoader.load(vessel_path) as SoulVesselData,
	}


static func save_vessel_entry(entry: Dictionary) -> Dictionary:
	var vessel := entry.get("vessel") as SoulVesselData
	var vessel_path := String(entry.get("path", ""))
	if vessel == null or vessel_path.is_empty():
		return {"ok": false, "error": "未选中有效魂器"}
	var prev_uid := _read_tres_uid(vessel_path)
	var err := ResourceSaver.save(vessel, vessel_path)
	if err != OK:
		return {"ok": false, "error": "保存魂器资源失败（%d）" % err}
	_restore_tres_uid(vessel_path, prev_uid)
	return {"ok": true}


static func delete_vessel(folder_name: String) -> Dictionary:
	var clean := folder_name.strip_edges()
	if clean.is_empty() or clean.contains("/") or clean.contains("\\") or clean.contains(".."):
		return {"ok": false, "error": "非法魂器目录名：%s" % folder_name}
	var dir_path := "%s/%s" % [VESSELS_DIR, clean]
	var abs_dir := ProjectSettings.globalize_path(dir_path)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return {"ok": false, "error": "目录不存在：%s" % dir_path}
	var rm_err := OS.move_to_trash(abs_dir)
	if rm_err != OK:
		rm_err = _remove_dir_recursive(abs_dir)
	if rm_err != OK:
		return {"ok": false, "error": "删除目录失败：%s（错误码 %d）" % [dir_path, rm_err]}
	var sync_res := sync_mod_json()
	if not bool(sync_res.get("ok", false)):
		return {"ok": false, "error": "文件已删，但同步 mod.json 失败：%s" % String(sync_res.get("error", ""))}
	return {"ok": true, "path": dir_path, "count": int(sync_res.get("count", 0))}


static func sync_mod_json() -> Dictionary:
	var file := FileAccess.open(MOD_JSON_PATH, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "无法读取 %s" % MOD_JSON_PATH}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return {"ok": false, "error": "mod.json 格式无效"}

	var root_dict := parsed as Dictionary
	var content: Dictionary = root_dict.get("content", {})
	var vessels := scan_vessels()
	var vessel_list: Array[Dictionary] = []
	for entry in vessels:
		var folder := String(entry["folder"])
		vessel_list.append({
			"id": "%s_vessel" % folder,
			"path": "vessels/%s/%s_vessel.tres" % [folder, folder],
		})
	content["vessels"] = vessel_list
	root_dict["content"] = content

	var out := FileAccess.open(MOD_JSON_PATH, FileAccess.WRITE)
	if out == null:
		return {"ok": false, "error": "无法写入 %s" % MOD_JSON_PATH}
	out.store_string(JSON.stringify(root_dict, "  ", false) + "\n")
	out.close()
	return {"ok": true, "count": vessel_list.size()}


static func validate_vessel(entry: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var vessel := entry.get("vessel") as SoulVesselData
	if vessel == null:
		errors.append("魂器资源为空")
		return errors
	if vessel.item_name.strip_edges().is_empty():
		errors.append("中文名 item_name 不能为空")
	if vessel.category != "VESSEL":
		errors.append("category 必须为 VESSEL")
	_validate_vessel_grid(vessel, errors)
	if vessel.tooltip_blocks.is_empty():
		errors.append("tooltip_blocks 不能为空")
	if not bool(entry.get("registered", false)):
		errors.append("尚未登记到 base_mods/core/mod.json（点「同步 mod.json」即可）")
	return errors


static func _validate_vessel_grid(vessel: SoulVesselData, errors: Array[String]) -> void:
	if vessel.vessel_kind != "COMBAT" and vessel.vessel_kind != "TOOL":
		errors.append("vessel_kind 必须为 COMBAT 或 TOOL")
	if vessel.columns <= 0 or vessel.rows <= 0:
		errors.append("外形占格必须 >= 1×1")
	if vessel.vessel_kind == "COMBAT" and (vessel.columns > 9 or vessel.rows > 3):
		errors.append("战斗魂器外形占格超过角色魂器网格上限 (9×3)")
	if vessel.container_columns <= 0 or vessel.container_rows <= 0:
		errors.append("内部容器尺寸必须 >= 1×1")


static func build_tooltip_bbcode(vessel: SoulVesselData) -> String:
	if vessel == null:
		return ""
	var lines := PackedStringArray()
	lines.append(VesselTooltip.TYPE_LINE)
	lines.append("")
	lines.append(TooltipText.SEPARATOR)
	if vessel.tooltip_blocks.is_empty():
		lines.append(TooltipText.EMPTY_TEXT)
	else:
		for i in range(vessel.tooltip_blocks.size()):
			if i > 0:
				lines.append(TooltipText.SEPARATOR)
			lines.append(vessel.tooltip_blocks[i])
	lines.append("")
	lines.append(
			VesselTooltip.GRID_SEPARATOR_FORMAT % [vessel.container_columns, vessel.container_rows]
	)
	for _col in range(vessel.container_columns):
		var cells := PackedStringArray()
		for _row in range(vessel.container_rows):
			cells.append("*")
		lines.append(" ".join(cells))
	lines.append(TooltipText.SEPARATOR)
	var title := TooltipText.escape_bbcode(vessel.item_name)
	return "[font_size=24][u]%s[/u][/font_size]\n%s" % [title, TooltipText.to_bbcode("\n".join(lines))]


static func _remove_dir_recursive(abs_dir: String) -> Error:
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return ERR_CANT_OPEN
	dir.include_hidden = true
	dir.include_navigational = false
	var child_dirs: Array[String] = []
	var child_files: Array[String] = []
	dir.list_dir_begin()
	var item := dir.get_next()
	while not item.is_empty():
		var child_path := abs_dir.path_join(item)
		if dir.current_is_dir():
			child_dirs.append(child_path)
		else:
			child_files.append(child_path)
		item = dir.get_next()
	dir.list_dir_end()
	dir = null
	for file_path in child_files:
		var del_err := DirAccess.remove_absolute(file_path)
		if del_err != OK:
			return del_err
	for sub_dir in child_dirs:
		var sub_err := _remove_dir_recursive(sub_dir)
		if sub_err != OK:
			return sub_err
	return DirAccess.remove_absolute(abs_dir)


static func _read_registered_vessel_ids() -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(MOD_JSON_PATH, FileAccess.READ)
	if file == null:
		return result
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return result
	var content: Dictionary = (parsed as Dictionary).get("content", {})
	var vessels: Variant = content.get("vessels", [])
	if vessels is Array:
		for item in vessels:
			if item is Dictionary:
				var vid := String((item as Dictionary).get("id", ""))
				if not vid.is_empty():
					result[vid] = true
	return result


static func _read_tres_uid(res_path: String) -> String:
	var file := FileAccess.open(res_path, FileAccess.READ)
	if file == null:
		return ""
	var header := file.get_line()
	file.close()
	var rx := RegEx.new()
	rx.compile('uid="(uid://[^"]+)"')
	var m := rx.search(header)
	return m.get_string(1) if m != null else ""


static func _restore_tres_uid(res_path: String, uid_text: String) -> void:
	if uid_text.is_empty():
		return
	var file := FileAccess.open(res_path, FileAccess.READ)
	if file == null:
		return
	var text := file.get_as_text()
	file.close()
	var nl := text.find("\n")
	var header := text.substr(0, nl) if nl >= 0 else text
	var rest := text.substr(nl) if nl >= 0 else ""
	if not header.begins_with("[gd_resource ") or header.contains(' uid="'):
		return
	var close_idx := header.rfind("]")
	if close_idx < 0:
		return
	var patched := (
			header.substr(0, close_idx)
			+ (' uid="%s"' % uid_text)
			+ header.substr(close_idx)
			+ rest
	)
	var out := FileAccess.open(res_path, FileAccess.WRITE)
	if out == null:
		return
	out.store_string(patched)
	out.close()
