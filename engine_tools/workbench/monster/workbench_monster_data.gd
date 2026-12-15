class_name WorkbenchMonsterData
extends RefCounted

const CORE_MOD_DIR := "res://base_mods/core/"
const CORE_MOD_JSON := "res://base_mods/core/mod.json"

var monsters: Array[Dictionary] = []
var souls: Array[Dictionary] = []
var vessels: Array[Dictionary] = []
var maps: Array[Dictionary] = []


func reload_all() -> void:
	monsters.clear()
	souls.clear()
	vessels.clear()
	maps.clear()
	var manifest := _read_manifest()
	var content: Dictionary = manifest.get("content", {})
	_load_monsters(content.get("monsters", []))
	_load_souls(content.get("souls", []))
	_load_vessels(content.get("vessels", []))
	_load_maps(content.get("maps", []))


func reload_souls() -> void:
	souls.clear()
	var manifest := _read_manifest()
	var content: Dictionary = manifest.get("content", {})
	_load_souls(content.get("souls", []))


func _read_manifest() -> Dictionary:
	if not FileAccess.file_exists(CORE_MOD_JSON):
		return {}
	var text := FileAccess.get_file_as_string(CORE_MOD_JSON)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _load_monsters(raw_list: Variant) -> void:
	if not (raw_list is Array):
		return
	for item in raw_list as Array:
		if not (item is Dictionary):
			continue
		var d := item as Dictionary
		var mid := String(d.get("id", ""))
		var rel := String(d.get("path", ""))
		var full_path := CORE_MOD_DIR + rel
		var res := ResourceLoader.load(full_path) as MonsterData
		if res == null:
			continue
		if res.content_id == &"":
			res.content_id = StringName(mid)
		monsters.append({
			"id": mid,
			"rel_path": rel,
			"path": full_path,
			"resource": res,
		})


func _load_souls(raw_list: Variant) -> void:
	if not (raw_list is Array):
		return
	for item in raw_list as Array:
		if not (item is Dictionary):
			continue
		var d := item as Dictionary
		var sid := String(d.get("id", ""))
		var rel := String(d.get("path", ""))
		var full_path := CORE_MOD_DIR + rel
		if not FileAccess.file_exists(full_path):
			continue
		var script := ResourceLoader.load(full_path, "", ResourceLoader.CACHE_MODE_REPLACE) as GDScript
		if script == null:
			continue
		var instance: Variant = script.new()
		if not (instance is SoulData):
			continue
		var res := instance as SoulData
		res.content_id = StringName(sid)
		souls.append({
			"id": sid,
			"path": full_path,
			"resource": res,
			"label": "%s (%s)" % [res.item_name if not res.item_name.is_empty() else sid, sid],
		})


func find_soul(soul_id: StringName) -> SoulData:
	for s in souls:
		if StringName(String(s.get("id", ""))) == soul_id:
			return s.get("resource") as SoulData
	return null


func _load_vessels(raw_list: Variant) -> void:
	if not (raw_list is Array):
		return
	for item in raw_list as Array:
		if not (item is Dictionary):
			continue
		var d := item as Dictionary
		var vid := String(d.get("id", ""))
		var rel := String(d.get("path", ""))
		var full_path := CORE_MOD_DIR + rel
		if not FileAccess.file_exists(full_path):
			continue
		var res := ResourceLoader.load(
				full_path,
				"",
				ResourceLoader.CACHE_MODE_REPLACE
		) as SoulVesselData
		if res == null:
			continue
		if res.content_id == &"":
			res.content_id = StringName(vid)
		vessels.append({
			"id": vid,
			"rel_path": rel,
			"path": full_path,
			"resource": res,
			"label": "%s (%s)" % [res.item_name if not res.item_name.is_empty() else vid, vid],
		})


func _load_maps(raw_list: Variant) -> void:
	if not (raw_list is Array):
		return
	for item in raw_list as Array:
		if not (item is Dictionary):
			continue
		var d := item as Dictionary
		var map_id := String(d.get("id", ""))
		var rel := String(d.get("path", ""))
		var full_path := CORE_MOD_DIR + rel
		var res := ResourceLoader.load(full_path) as MapData
		if res == null:
			continue
		maps.append({
			"id": map_id,
			"path": full_path,
			"resource": res,
			"label": res.display_name if not res.display_name.is_empty() else map_id,
		})


func save_monster(entry: Dictionary) -> Dictionary:
	var monster := entry.get("resource") as MonsterData
	var path := String(entry.get("path", ""))
	if monster == null or path.is_empty():
		return {"ok": false, "message": "无效怪物资源"}
	if monster.anim_config != null:
		var anim_path := monster.anim_config.resource_path
		if anim_path.is_empty():
			var base_dir := path.get_base_dir()
			var stem := String(entry.get("id", "monster")).trim_suffix("_monster")
			anim_path = "%s/%s_anim.tres" % [base_dir, stem]
			monster.anim_config.resource_path = anim_path
		var anim_err := ResourceSaver.save(monster.anim_config, anim_path)
		if anim_err != OK:
			return {"ok": false, "message": "保存动画配置失败 (err=%d)" % anim_err}
	var err := ResourceSaver.save(monster, path)
	if err != OK:
		return {"ok": false, "message": "保存怪物资源失败 (err=%d)" % err}
	return {"ok": true, "message": "已保存 %s" % path.get_file()}


func save_vessel(entry: Dictionary) -> Dictionary:
	var vessel := entry.get("resource") as SoulVesselData
	var path := String(entry.get("path", ""))
	if vessel == null or path.is_empty():
		return {"ok": false, "message": "无效魂器资源"}
	var err := ResourceSaver.save(vessel, path)
	if err != OK:
		return {"ok": false, "message": "保存魂器资源失败 (err=%d)" % err}
	return {"ok": true, "message": "已保存 %s" % path.get_file()}


func create_new_monster(
		raw_slug: String,
		display_name: String,
		unit_kind: MonsterData.UnitKind,
		tier: MonsterData.Tier
) -> Dictionary:
	var slug := _sanitize_slug(raw_slug)
	if slug.is_empty():
		return {"ok": false, "message": "ID 仅支持小写字母、数字与下划线"}
	var monster_id := slug if slug.ends_with("_monster") else (slug + "_monster")
	var folder_slug := monster_id.trim_suffix("_monster")
	if _has_monster_id(monster_id):
		return {"ok": false, "message": "怪物 ID 已存在：%s" % monster_id}

	var rel_dir := "monsters/%s" % folder_slug
	var full_dir := CORE_MOD_DIR + rel_dir
	var abs_dir := ProjectSettings.globalize_path(full_dir)
	var mk_err := DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK:
		return {"ok": false, "message": "创建目录失败 (err=%d)" % mk_err}

	var anim_path := "%s/%s_anim.tres" % [full_dir, folder_slug]
	var anim := UnitAnimConfig.new()
	var anim_err := ResourceSaver.save(anim, anim_path)
	if anim_err != OK:
		return {"ok": false, "message": "写入动画资源失败 (err=%d)" % anim_err}
	anim = ResourceLoader.load(anim_path) as UnitAnimConfig

	var rel_path := "%s/%s.tres" % [rel_dir, monster_id]
	var full_path := CORE_MOD_DIR + rel_path
	var m := MonsterData.new()
	m.content_id = StringName(monster_id)
	m.display_name = (
			display_name.strip_edges()
			if not display_name.strip_edges().is_empty()
			else folder_slug
	)
	m.unit_kind = unit_kind
	m.tier = tier
	m.health_per_level = 100.0
	m.move_speed = 11.0
	m.body_radius = 8.0
	m.movement_style = MonsterData.MovementStyle.CHASE
	m.attack_ai = (
			MonsterData.AttackAI.GUARD_PLAYER
			if unit_kind == MonsterData.UnitKind.FRIEND
			else MonsterData.AttackAI.NEAREST
	)
	m.anim_config = anim
	var save_err := ResourceSaver.save(m, full_path)
	if save_err != OK:
		return {"ok": false, "message": "写入怪物资源失败 (err=%d)" % save_err}

	var reg_err := _register_monster_in_manifest(monster_id, rel_path)
	if not reg_err.is_empty():
		return {"ok": false, "message": reg_err}

	reload_all()
	return {"ok": true, "id": monster_id, "message": "已创建并注册 %s" % monster_id}


func _has_monster_id(monster_id: String) -> bool:
	for existing in monsters:
		if String(existing.get("id", "")) == monster_id:
			return true
	return false


func _register_monster_in_manifest(monster_id: String, rel_path: String) -> String:
	var manifest := _read_manifest()
	if manifest.is_empty():
		return "读取 base_mods/core/mod.json 失败"
	var content: Dictionary = manifest.get("content", {})
	var list: Array = content.get("monsters", [])
	for item in list:
		if item is Dictionary and String((item as Dictionary).get("id", "")) == monster_id:
			return ""
	list.append({"id": monster_id, "path": rel_path})
	list.sort_custom(func(a: Variant, b: Variant) -> bool:
		return String((a as Dictionary).get("id", "")) < String((b as Dictionary).get("id", ""))
	)
	content["monsters"] = list
	manifest["content"] = content
	var file := FileAccess.open(CORE_MOD_JSON, FileAccess.WRITE)
	if file == null:
		return "写入 base_mods/core/mod.json 失败"
	file.store_string(JSON.stringify(manifest, "  ") + "\n")
	file.close()
	return ""


func _sanitize_slug(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	var out := ""
	for i in range(s.length()):
		var ch := s[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_":
			out += ch
	return out.strip_edges()


func format_soul_summary(soul: SoulData) -> String:
	if soul == null:
		return "未指定魂灵"
	var parts: Array[String] = []
	var cd := _read_attr(soul, SoulAttrKeys.COOLDOWN_MAX)
	if cd > 0.0:
		parts.append("CD %.1fs" % cd)
	var dmg := _read_attr(soul, SoulAttrKeys.DAMAGE)
	if dmg > 0.0:
		parts.append("伤害 %.0f" % dmg)
	parts.append("范围 %s" % soul.use_ring_label())
	if parts.is_empty():
		parts.append("被动/增益")
	return " · ".join(parts)


func _read_attr(soul: SoulData, key: StringName) -> float:
	if soul.base_attributes.has(key):
		return float(soul.base_attributes[key])
	var s_key := String(key)
	if soul.base_attributes.has(s_key):
		return float(soul.base_attributes[s_key])
	return 0.0


func collect_audit_warnings(monster: MonsterData) -> Array[String]:
	if monster == null:
		return ["未选择怪物"]
	var warnings := monster.collect_problems()
	if monster.icon == null:
		warnings.append("缺少图鉴/战斗图标 (icon)")
	if monster.mesh_3d_path.is_empty() or monster.resolve_mesh_3d() == null:
		warnings.append("缺少 3D 模型 (mesh_3d_path)")
	if monster.anim_config == null:
		warnings.append("未绑定独立动画配置 (anim_config)，当前使用默认值")
	if monster.soul_entries.is_empty():
		warnings.append("未配置任何魂灵 (soul_entries)")
	return warnings
