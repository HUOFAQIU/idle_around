@tool
extends RefCounted

const SOULS_DIR: String = "res://base_mods/core/souls"
const MOD_JSON_PATH: String = "res://base_mods/core/mod.json"


static func scan_souls() -> Array[Dictionary]:
	var registered := _read_registered_soul_ids()
	var results: Array[Dictionary] = []
	var dir := DirAccess.open(SOULS_DIR)
	if dir == null:
		return results
	dir.list_dir_begin()
	var folder := dir.get_next()
	while not folder.is_empty():
		if not folder.begins_with(".") and dir.current_is_dir():
			var soul_path := "%s/%s/%s_soul.gd" % [SOULS_DIR, folder, folder]
			if ResourceLoader.exists(soul_path):
				var script := ResourceLoader.load(soul_path) as GDScript
				if script != null:
					var res: Variant = script.new()
					if res is SoulData:
						var soul := res as SoulData
						var soul_id := "%s_soul" % folder
						soul.content_id = StringName(soul_id)
						results.append({
							"id": soul_id,
							"folder": folder,
							"path": soul_path,
							"soul": soul,
							"registered": registered.has(soul_id),
						})
		folder = dir.get_next()
	dir.list_dir_end()
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["folder"]) < String(b["folder"]))
	return results


static func get_size_tag(soul: SoulData) -> StringName:
	if soul == null:
		return &"Soul.tags.Small"
	var st := soul.size_tag()
	return st if st != &"" else &"Soul.tags.Small"


static func read_source(soul_path: String) -> String:
	if soul_path.is_empty() or not FileAccess.file_exists(soul_path):
		return ""
	return FileAccess.get_file_as_string(soul_path)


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
	var souls := scan_souls()
	var soul_list: Array[Dictionary] = []
	for entry in souls:
		var folder := String(entry["folder"])
		soul_list.append({
			"id": "%s_soul" % folder,
			"path": "souls/%s/%s_soul.gd" % [folder, folder],
		})
	content["souls"] = soul_list
	root_dict["content"] = content

	var out := FileAccess.open(MOD_JSON_PATH, FileAccess.WRITE)
	if out == null:
		return {"ok": false, "error": "无法写入 %s" % MOD_JSON_PATH}
	out.store_string(JSON.stringify(root_dict, "  ", false) + "\n")
	out.close()
	return {"ok": true, "count": soul_list.size()}


static func validate_soul(entry: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var soul := entry.get("soul") as SoulData
	if soul == null:
		errors.append("魂灵脚本实例化失败")
		return errors
	if soul.item_name.strip_edges().is_empty():
		errors.append("中文名 item_name 不能为空")
	errors.append_array(soul.collect_problems())
	if soul.tooltip_blocks.is_empty():
		errors.append("tooltip_blocks 不能为空")
	if not bool(entry.get("registered", false)):
		errors.append("尚未登记到 base_mods/core/mod.json（点「同步 mod.json」即可）")
	return errors


static func _read_registered_soul_ids() -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(MOD_JSON_PATH, FileAccess.READ)
	if file == null:
		return result
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return result
	var content: Dictionary = (parsed as Dictionary).get("content", {})
	var souls: Variant = content.get("souls", [])
	if souls is Array:
		for item in souls:
			if item is Dictionary:
				var sid := String((item as Dictionary).get("id", ""))
				if not sid.is_empty():
					result[sid] = true
	return result
