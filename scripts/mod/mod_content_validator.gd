class_name ModContentValidator
extends RefCounted

const CONTENT_NAMING: GDScript = preload("res://scripts/mod/content_naming.gd")
const MOD_PATHS: GDScript = preload("res://scripts/mod/mod_paths.gd")

var _report_error: Callable
var _content_root_of: Callable
var _validated_effect_ids: Dictionary = {}
var _overrides: Dictionary = {}


func _init(report_error: Callable, content_root_of: Callable) -> void:
	_report_error = report_error
	_content_root_of = content_root_of


func validate_content_id(mod: ModInfo, spec: Dictionary, raw_id: String) -> bool:
	var global_namespace := mod.manifest.content_namespace == "global"
	if bool(spec.get("is_tag", false)):
		var cue_prefix := _cue_tag_prefix(mod)
		if not global_namespace and (not raw_id.begins_with(cue_prefix) or raw_id.length() == cue_prefix.length()):
			_report_error.call(mod, "cue 标签必须使用 %s 前缀：%s" % [cue_prefix, raw_id])
			return false
		if not CONTENT_NAMING.is_valid_tag(raw_id):
			_report_error.call(mod, "cue 标签不是合法 GAS 标签：%s" % raw_id)
			return false
		return true

	if not global_namespace and not raw_id.begins_with(String(mod.id) + ":"):
		_report_error.call(mod, "内容 ID 必须以 %s: 开头：%s" % [mod.id, raw_id])
		return false
	var local_id: String = CONTENT_NAMING.local_id_of(StringName(raw_id), mod.id)
	if not CONTENT_NAMING.is_valid_local_id(local_id):
		_report_error.call(mod, "内容 ID 不合法（小写 snake_case）：%s" % raw_id)
		return false
	var suffix := String(spec.get("id_suffix", ""))
	if suffix.is_empty():
		return true
	if not local_id.ends_with(suffix) or local_id.length() <= suffix.length():
		_report_error.call(mod, "%s ID 应以 %s 结尾：%s" % [String(spec.get("label", "内容")), suffix, raw_id])
		return false
	return true



func validate_soul_vocabulary(mod: ModInfo, soul: SoulData) -> void:
	for type in soul.types:
		if not _is_soul_type(type):
			_report_error.call(mod, "魂灵 %s 的类型应为 Soul.types.<PascalName>：%s" % [soul.content_id, type])
	for tag in soul.tags:
		if not _is_soul_tag(tag):
			_report_error.call(mod, "魂灵 %s 的标签应为 Soul.tags.<PascalName>：%s" % [soul.content_id, tag])
	var size_count := 0
	for tag in soul.tags:
		if SoulData.SIZE_TAGS.has(tag):
			size_count += 1
	if size_count != 1:
		_report_error.call(mod, "魂灵 %s 必须且只能带一个尺寸标签（Small/Medium/Large）：实际 %d 个" % [
			soul.content_id, size_count,
		])
	for raw_key in soul.base_attributes:
		var attr_key := StringName(String(raw_key))
		if not SoulAttrKeys.is_known(attr_key):
			_report_error.call(mod, "魂灵 %s 的 base_attributes 包含未知属性键：%s" % [soul.content_id, attr_key])
	for ab in soul.abilities:
		if ab == null:
			continue
		if ab.max_range < 0.0:
			_report_error.call(mod, "魂灵 %s 的能力 max_range 不能为负：%.1f" % [soul.content_id, ab.max_range])
		_validate_filter(mod, ab.trigger_filter, soul.content_id)
		for prereq in ab.prereqs:
			if prereq != null:
				_validate_filter(mod, prereq.filter, soul.content_id)
		for act in ab.actions:
			if act != null:
				_validate_filter(mod, act.soul_filter, soul.content_id)
	for aura in soul.auras:
		if aura == null:
			continue
		_validate_aura(mod, aura, soul.content_id)


func validate_monster_config(mod: ModInfo, monster: MonsterData) -> void:
	if monster.display_name.is_empty():
		_report_error.call(mod, "怪物 %s 缺少 display_name" % monster.content_id)
	if monster.health_per_level <= 0.0:
		_report_error.call(mod, "怪物 %s 的 health_per_level 必须大于 0：%s" % [monster.content_id, monster.health_per_level])
	if monster.move_speed < 0.0:
		_report_error.call(mod, "怪物 %s 的 move_speed 不能为负：%s" % [monster.content_id, monster.move_speed])


func validate_vessel_config(mod: ModInfo, vessel: SoulVesselData) -> void:
	if vessel.category != "VESSEL":
		_report_error.call(mod, "魂器 %s 的 category 应为 VESSEL：%s" % [vessel.content_id, vessel.category])
	if vessel.columns <= 0 or vessel.rows <= 0:
		_report_error.call(mod, "魂器 %s 的物品占格必须大于 0：%dx%d" % [vessel.content_id, vessel.columns, vessel.rows])
	if vessel.container_columns <= 0 or vessel.container_rows <= 0:
		_report_error.call(mod, "魂器 %s 的容器尺寸必须大于 0：%dx%d" % [
			vessel.content_id, vessel.container_columns, vessel.container_rows
		])
	if vessel.vessel_kind != "COMBAT" and vessel.vessel_kind != "TOOL":
		_report_error.call(mod, "魂器 %s 的类型应为 COMBAT / TOOL：%s" % [vessel.content_id, vessel.vessel_kind])
	if vessel.tooltip_blocks.is_empty():
		_report_error.call(mod, "魂器 %s 缺少 tooltip_blocks" % vessel.content_id)
	for aura in vessel.vessel_auras:
		if aura == null:
			_report_error.call(mod, "魂器 %s 的 vessel_auras 列表里有空项" % vessel.content_id)
			continue
		_validate_aura(mod, aura, vessel.content_id)


func validate_soul_tags(mod: ModInfo, soul: SoulData) -> void:
	if soul is PassiveSoulData:
		_validate_effects(mod, (soul as PassiveSoulData).passive_effects, soul.content_id)
	for ab in soul.abilities:
		if ab == null:
			continue
		for tag in ab.triggers:
			_validate_tag(mod, tag, "Event.", "魂灵 %s 的 ability.triggers" % soul.content_id)
		for act in ab.actions:
			if act == null:
				continue
			_validate_tag(mod, act.hit_cue_tag, "Cue.", "魂灵 %s 的 action.hit_cue_tag" % soul.content_id)
			if act.custom_effect != null:
				_validate_effect_tags(mod, act.custom_effect, soul.content_id)


func validate_skill_steps(mod: ModInfo, soul: SoulData) -> void:
	for index in soul.abilities.size():
		var ab := soul.abilities[index]
		var ab_no := index + 1
		if ab == null:
			_report_error.call(mod, "魂灵 %s 的第 %d 条能力为空" % [soul.content_id, ab_no])
			continue
		if ab.triggers.is_empty():
			_report_error.call(mod, "魂灵 %s 的第 %d 条能力缺少触发事件" % [soul.content_id, ab_no])
		if ab.actions.is_empty():
			_report_error.call(mod, "魂灵 %s 的第 %d 条能力没有任何动作" % [soul.content_id, ab_no])
		for act in ab.actions:
			if act == null:
				_report_error.call(mod, "魂灵 %s 的第 %d 条能力包含空动作" % [soul.content_id, ab_no])
				continue
			if act.max_range < 0.0:
				_report_error.call(mod, "魂灵 %s 的动作 max_range 不能为负：%.1f" % [soul.content_id, act.max_range])
			if act.unit_count < 0 or act.soul_count < 0:
				_report_error.call(mod, "魂灵 %s 的动作目标数不能为负" % soul.content_id)


func _validate_filter(mod: ModInfo, filter: SoulFilter, owner_id: StringName) -> void:
	if filter == null:
		return
	for t in filter.required_types:
		if not _is_soul_type(t):
			_report_error.call(mod, "%s 过滤器 required_types 应为 Soul.types.<PascalName>：%s" % [owner_id, t])
	for t in filter.any_types:
		if not _is_soul_type(t):
			_report_error.call(mod, "%s 过滤器 any_types 应为 Soul.types.<PascalName>：%s" % [owner_id, t])
	for tag in filter.required_tags:
		if not _is_soul_tag(tag):
			_report_error.call(mod, "%s 过滤器 required_tags 应为 Soul.tags.<PascalName>：%s" % [owner_id, tag])
	for tag in filter.excluded_tags:
		if not _is_soul_tag(tag):
			_report_error.call(mod, "%s 过滤器 excluded_tags 应为 Soul.tags.<PascalName>：%s" % [owner_id, tag])
	for child in filter.children:
		_validate_filter(mod, child, owner_id)


func _validate_aura(mod: ModInfo, aura: SoulAura, owner_id: StringName) -> void:
	if aura.target_attr == &"" or not SoulAttrKeys.is_known(aura.target_attr):
		_report_error.call(mod, "%s 的光环 target_attr 不合法：%s" % [owner_id, aura.target_attr])
	_validate_filter(mod, aura.target_filter, owner_id)
	_validate_filter(mod, aura.count_filter, owner_id)
	for prereq in aura.prereqs:
		if prereq != null:
			_validate_filter(mod, prereq.filter, owner_id)


func _is_soul_type(value: StringName) -> bool:
	var text := String(value)
	return text.begins_with("Soul.types.") and CONTENT_NAMING.is_valid_tag(text.trim_prefix("Soul.types."))


func _is_soul_tag(value: StringName) -> bool:
	var text := String(value)
	return text.begins_with("Soul.tags.") and CONTENT_NAMING.is_valid_tag(text.trim_prefix("Soul.tags."))


func _validate_effects(mod: ModInfo, effects: Array[GameplayEffect], mod_owner: StringName) -> void:
	for effect in effects:
		if effect != null:
			_validate_effect_tags(mod, effect, mod_owner)


func _validate_effect_tags(mod: ModInfo, effect: GameplayEffect, mod_owner: StringName) -> void:
	var effect_id := effect.get_instance_id()
	if _validated_effect_ids.has(effect_id):
		return
	_validated_effect_ids[effect_id] = true

	for tag in effect.granted_tags:
		_validate_tag(mod, tag, "", "效果 %s 的 granted_tags" % mod_owner)
	for tag in effect.remove_effects_with_tags:
		_validate_tag(mod, tag, "", "效果 %s 的 remove_effects_with_tags" % mod_owner)
	for tag in effect.application_cue_tags:
		_validate_tag(mod, tag, "Cue.", "效果 %s 的 application_cue_tags" % mod_owner)
	for tag in effect.persistent_cue_tags:
		_validate_tag(mod, tag, "Cue.", "效果 %s 的 persistent_cue_tags" % mod_owner)
	for tag in effect.periodic_cue_tags:
		_validate_tag(mod, tag, "Cue.", "效果 %s 的 periodic_cue_tags" % mod_owner)
	for tag in effect.removal_cue_tags:
		_validate_tag(mod, tag, "Cue.", "效果 %s 的 removal_cue_tags" % mod_owner)
	for tag in effect.event_tags:
		_validate_tag(mod, tag, "Event.", "效果 %s 的 event_tags" % mod_owner)

	for execution in effect.executions:
		_validate_execution_fields(mod, execution, mod_owner)
	for overflow in effect.overflow_effects:
		if overflow != null:
			_validate_effect_tags(mod, overflow, mod_owner)


func _validate_execution_fields(mod: ModInfo, execution: Variant, mod_owner: StringName) -> void:
	if execution is StatusApplyExecution:
		var status := execution as StatusApplyExecution
		if not StatusText.NAMES.has(status.attribute_name):
			_report_error.call(mod, "效果 %s 的 StatusApplyExecution.attribute_name 不合法：%s（应为 burn / poison / regen）" % [mod_owner, status.attribute_name])
		if status.base_amount < 0.0:
			_report_error.call(mod, "效果 %s 的 StatusApplyExecution.base_amount 不能为负：%s" % [mod_owner, status.base_amount])
	elif execution is SoulDamageExecution:
		var damage := execution as SoulDamageExecution
		if damage.base_damage < 0.0:
			_report_error.call(mod, "效果 %s 的伤害执行 base_damage 不能为负：%s" % [mod_owner, damage.base_damage])
	elif execution is HealExecution:
		var heal := execution as HealExecution
		if heal.base_heal < 0.0:
			_report_error.call(mod, "效果 %s 的 HealExecution.base_heal 不能为负：%s" % [mod_owner, heal.base_heal])
		if heal.cleanse_ratio < 0.0 or heal.cleanse_ratio > 1.0:
			_report_error.call(mod, "效果 %s 的 HealExecution.cleanse_ratio 必须在 0～1：%s" % [mod_owner, heal.cleanse_ratio])
	elif execution is ShieldExecution:
		var shield := execution as ShieldExecution
		if shield.base_shield < 0.0:
			_report_error.call(mod, "效果 %s 的 ShieldExecution.base_shield 不能为负：%s" % [mod_owner, shield.base_shield])


func _validate_tag(mod: ModInfo, tag: StringName, required_prefix: String, context: String) -> void:
	if tag.is_empty():
		return
	var text := String(tag)
	if not CONTENT_NAMING.is_valid_tag(text):
		_report_error.call(mod, "%s 不是合法 GAS 标签：%s" % [context, text])
		return
	if not required_prefix.is_empty() and not text.begins_with(required_prefix):
		_report_error.call(mod, "%s 应以 %s 开头：%s" % [context, required_prefix, text])


func validate_overrides(mod: ModInfo) -> void:
	for raw_path in mod.manifest.overrides:
		var path := raw_path.simplify_path()
		if not path.begins_with("res://"):
			_report_error.call(mod, "override 必须是 res:// 路径：%s" % raw_path)
			continue
		if _is_protected_override(path):
			_report_error.call(mod, "不允许覆盖受保护路径：%s" % path)
			continue
		if not ResourceLoader.exists(path):
			_report_error.call(mod, "override 目标不存在：%s" % path)
			continue
		if _overrides.has(path) and _overrides[path] != mod.id:
			_report_error.call(mod, "override 路径已被 %s 覆盖：%s" % [_overrides[path], path])
		_overrides[path] = mod.id


func _is_protected_override(path: String) -> bool:
	if path == "res://project.godot":
		return true
	if path.begins_with("res://.godot/"):
		return true
	if path.begins_with("res://scripts/mod/"):
		return true
	if path.begins_with(MOD_PATHS.BUILTIN_MODS_DIR + "/") and path.ends_with("/mod.json"):
		return true
	return false


func _cue_tag_prefix(mod: ModInfo) -> String:
	return "Cue.Mod.%s." % CONTENT_NAMING.to_pascal(String(mod.id))
