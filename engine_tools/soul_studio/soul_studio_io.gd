@tool
extends RefCounted

const SOULS_DIR: String = "res://base_mods/core/souls"
const MOD_JSON_PATH: String = "res://base_mods/core/mod.json"
const SCANLINE_SHADER_PATH: String = "res://assets/shaders/soul_scanline.gdshader"

const SIZE_TO_GRID := {
	&"Soul.tags.Small": Vector2i(1, 2),
	&"Soul.tags.Medium": Vector2i(2, 2),
	&"Soul.tags.Large": Vector2i(3, 2),
}

const SIZE_TO_ICON := {
	&"Soul.tags.Small": "res://assets/textures/soul_small.png",
	&"Soul.tags.Medium": "res://assets/textures/soul_medium.png",
	&"Soul.tags.Large": "res://assets/textures/soul_large.png",
}

const KNOWN_EFFECT_TAGS: Array[StringName] = [
	&"Soul.tags.Damage",
	&"Soul.tags.DamageReference",
	&"Soul.tags.Poison",
	&"Soul.tags.Burn",
	&"Soul.tags.Shield",
	&"Soul.tags.Heal",
	&"Soul.tags.Regen",
	&"Soul.tags.Haste",
	&"Soul.tags.Slow",
	&"Soul.tags.Freeze",
	&"Soul.tags.Charge",
]

const KNOWN_TYPES: Array[StringName] = [
	&"Soul.types.Wolf",
	&"Soul.types.Animal",
	&"Soul.types.Weapon",
	&"Soul.types.Slime",
]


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
			var soul_path := "%s/%s/%s_soul.tres" % [SOULS_DIR, folder, folder]
			if ResourceLoader.exists(soul_path):
				var res := ResourceLoader.load(soul_path) as SoulData
				if res != null:
					var soul_id := "%s_soul" % folder
					results.append({
						"id": soul_id,
						"folder": folder,
						"path": soul_path,
						"soul": res,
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
	for tag in soul.tags:
		if SIZE_TO_GRID.has(tag):
			return tag
	return &"Soul.tags.Small"


static func set_size_tag(soul: SoulData, size_tag: StringName) -> void:
	if soul == null or not SIZE_TO_GRID.has(size_tag):
		return
	var next_tags: Array[StringName] = [size_tag]
	for tag in soul.tags:
		if not SIZE_TO_GRID.has(tag) and not next_tags.has(tag):
			next_tags.append(tag)
	soul.tags = next_tags
	var grid: Vector2i = SIZE_TO_GRID[size_tag]
	soul.columns = grid.x
	soul.rows = grid.y


static func create_new_soul(folder_name: String, display_name: String, size_tag: StringName) -> Dictionary:
	var clean_id := folder_name.strip_edges().to_lower()
	if clean_id.is_empty():
		return {"ok": false, "error": "魂灵目录 ID 不能为空"}
	var id_regex := RegEx.new()
	id_regex.compile("^[a-z][a-z0-9_]{1,48}$")
	if id_regex.search(clean_id) == null:
		return {"ok": false, "error": "ID 必须为小写 snake_case（如 tan_tiao_ning_jiao）"}

	var dir_path := "%s/%s" % [SOULS_DIR, clean_id]
	var soul_path := "%s/%s_soul.tres" % [dir_path, clean_id]
	var skill_path := "%s/%s_skill.tres" % [dir_path, clean_id]
	if ResourceLoader.exists(soul_path):
		return {"ok": false, "error": "已存在同名魂灵：%s" % soul_path}

	var abs_dir := ProjectSettings.globalize_path(dir_path)
	var mk_err := DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK:
		return {"ok": false, "error": "无法创建目录：%s（%d）" % [dir_path, mk_err]}

	var skill := _build_default_skill()
	var save_skill_err := ResourceSaver.save(skill, skill_path)
	if save_skill_err != OK:
		return {"ok": false, "error": "保存技能失败：%s（%d）" % [skill_path, save_skill_err]}
	var saved_skill := ResourceLoader.load(skill_path) as SkillDefinition

	var soul := SoulData.new()
	soul.item_name = display_name.strip_edges() if not display_name.strip_edges().is_empty() else clean_id
	soul.category = "SOUL"
	soul.skill = saved_skill
	set_size_tag(soul, size_tag)
	soul.tags.append(&"Soul.tags.Damage")
	soul.tooltip_blocks = Array([
		"( {cooldown} 秒 )\n> 对血量百分比最低的目标造成 {damage} 点伤害",
	], TYPE_STRING, &"", null)
	soul.emotion_ranges = {
		&"cooldown": Vector2(5.0, 2.5),
		&"damage": Vector2(15.0, 45.0),
	}
	var icon_path := String(SIZE_TO_ICON.get(size_tag, SIZE_TO_ICON[&"Soul.tags.Small"]))
	if ResourceLoader.exists(icon_path):
		soul.icon = ResourceLoader.load(icon_path) as Texture2D
	soul.material = _build_scanline_material()

	var save_soul_err := ResourceSaver.save(soul, soul_path)
	if save_soul_err != OK:
		return {"ok": false, "error": "保存魂灵失败：%s（%d）" % [soul_path, save_soul_err]}

	return {
		"ok": true,
		"folder": clean_id,
		"id": "%s_soul" % clean_id,
		"path": soul_path,
		"soul": ResourceLoader.load(soul_path) as SoulData,
	}


static func save_soul_entry(entry: Dictionary) -> Dictionary:
	var soul := entry.get("soul") as SoulData
	var soul_path := String(entry.get("path", ""))
	if soul == null or soul_path.is_empty():
		return {"ok": false, "error": "未选中有效魂灵"}
	if soul.skill != null and not soul.skill.resource_path.is_empty():
		var skill_err := ResourceSaver.save(soul.skill, soul.skill.resource_path)
		if skill_err != OK:
			return {"ok": false, "error": "保存技能资源失败（%d）" % skill_err}
	var soul_err := ResourceSaver.save(soul, soul_path)
	if soul_err != OK:
		return {"ok": false, "error": "保存魂灵资源失败（%d）" % soul_err}
	return {"ok": true}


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
	var soul_list: Array = []
	for entry in souls:
		var folder := String(entry["folder"])
		soul_list.append({
			"id": "%s_soul" % folder,
			"path": "souls/%s/%s_soul.tres" % [folder, folder],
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
		errors.append("魂灵资源为空")
		return errors
	if soul.item_name.strip_edges().is_empty():
		errors.append("中文名 item_name 不能为空")
	if soul.category != "SOUL":
		errors.append("category 必须为 SOUL")
	var size_tags: Array[StringName] = []
	for tag in soul.tags:
		if SIZE_TO_GRID.has(tag):
			size_tags.append(tag)
	if size_tags.size() != 1:
		errors.append("必须恰好包含 1 个尺寸标签（当前 %d 个）" % size_tags.size())
	else:
		var expected: Vector2i = SIZE_TO_GRID[size_tags[0]]
		if soul.columns != expected.x or soul.rows != expected.y:
			errors.append("占格 %dx%d 与尺寸标签不匹配（应为 %dx%d）" % [soul.columns, soul.rows, expected.x, expected.y])
	if soul.tooltip_blocks.is_empty():
		errors.append("tooltip_blocks 不能为空")
	for key in soul.emotion_ranges:
		var emo_id := StringName(String(key))
		if not SoulEmotion.is_valid(emo_id):
			errors.append("未知情绪键：%s" % String(emo_id))
	if soul.skill != null:
		if soul.skill.steps.is_empty() and soul.skill.self_effects.is_empty():
			errors.append("技能 steps 与 self_effects 不能同时为空")
		if soul.skill.cooldown_seconds <= 0.0:
			errors.append("主动魂灵 cooldown_seconds 应大于 0")
	if not bool(entry.get("registered", false)):
		errors.append("尚未登记到 base_mods/core/mod.json（点「同步 mod.json」即可）")
	return errors


static func _build_default_skill() -> SkillDefinition:
	var query := GameplayTagQuery.new()
	query.ignore_tags = Array([&"State.Dead"], TYPE_STRING_NAME, &"", null)

	var exec := SoulDamageExecution.new()
	exec.base_damage = 25.0

	var effect := GameplayEffect.new()
	effect.application_query = query
	var execs: Array[GameplayExecutionCalculation] = [exec]
	effect.executions = execs

	var rule := TargetRule.new()
	rule.mode = TargetRule.Mode.LOWEST_HP_PERCENT
	rule.count = 1
	rule.camp = TargetRule.Camp.ENEMY
	rule.max_range = 32.0

	var step := UnitSkillStep.new()
	step.target_rule = rule
	var effects: Array[GameplayEffect] = [effect]
	step.effects = effects

	var skill := SkillDefinition.new()
	skill.cooldown_seconds = 4.0
	skill.cast_times = 1
	var steps: Array[SkillStep] = [step]
	skill.steps = steps
	return skill


static func _build_scanline_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	if ResourceLoader.exists(SCANLINE_SHADER_PATH):
		mat.shader = ResourceLoader.load(SCANLINE_SHADER_PATH) as Shader
	mat.set_shader_parameter("line_color", Color(0.54902, 0.85098, 1.0, 1.0))
	mat.set_shader_parameter("band_width", 0.16)
	mat.set_shader_parameter("intensity", 1.0)
	mat.set_shader_parameter("enable", 0.0)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("freeze", 0.0)
	mat.set_shader_parameter("freeze_color", Color(0.58, 0.86, 1.0, 1.0))
	return mat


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


static func find_soul_references(folder_name: String) -> Array[String]:
	var refs: Array[String] = []
	var needle := "souls/%s/" % folder_name
	var monsters_dir := DirAccess.open("res://base_mods/core/monsters")
	if monsters_dir == null:
		return refs
	monsters_dir.list_dir_begin()
	var m_folder := monsters_dir.get_next()
	while not m_folder.is_empty():
		if not m_folder.begins_with(".") and monsters_dir.current_is_dir():
			var m_path := "res://base_mods/core/monsters/%s/%s_monster.tres" % [m_folder, m_folder]
			if FileAccess.file_exists(m_path):
				var f := FileAccess.open(m_path, FileAccess.READ)
				if f != null:
					var content := f.get_as_text()
					f.close()
					if content.contains(needle):
						refs.append(m_path)
		m_folder = monsters_dir.get_next()
	monsters_dir.list_dir_end()
	return refs


static func delete_soul(folder_name: String) -> Dictionary:
	var clean := folder_name.strip_edges()
	if clean.is_empty() or clean.contains("/") or clean.contains("\\") or clean.contains(".."):
		return {"ok": false, "error": "非法魂灵目录名：%s" % folder_name}
	var dir_path := "%s/%s" % [SOULS_DIR, clean]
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
