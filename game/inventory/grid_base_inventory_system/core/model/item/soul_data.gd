extends ItemData
class_name SoulData

const SIZE_TAGS : Array[StringName] = [
	&"Soul.tags.Small",
	&"Soul.tags.Medium",
	&"Soul.tags.Large",
]

## 统一属性表模板基础值（键见 SoulAttrKeys，例：cooldown_max / damage / multicast）
@export var base_attributes: Dictionary = {}

## 统一能力列表（主动 Event.Combat.SelfUsed 与被动事件共模型）
@export var abilities: Array[SoulAbility] = []

## 动态光环列表（三阶段 ADD → MUL → DERIVED 重算）
@export var auras: Array[SoulAura] = []

## tooltip 正文段落；格式化器用分隔线连接，{cooldown}/{cast_times}/{damage}/{damage_per_soul}/{effect_duration} 会替换。
## 留空 = 不提供正文，tooltip 显示「无」。
@export var tooltip_blocks: Array[String] = []

## 魂灵类型：语义分类（例：Soul.types.Wolf），供过滤器筛选；显示名见 SoulText
@export var types: Array[StringName] = []

## 魂灵标签：见闻窗口筛选用（例：Soul.tags.Small、Soul.tags.Burn）
@export var tags: Array[StringName] = []

## 情绪参数范围：情绪 ID → Vector2(最低端值, 最高端值)；占比 0 取左端，100 取右端。
## 冷却写在冷却情绪键下，其余键为有效情绪；空 = 这颗魂灵不参与情绪系统。
@export var emotion_ranges: Dictionary = {}

## 实例情绪构成：情绪 ID → 整数百分比，合计 100；模板为空，由掉落时 roll 写入。
@export var emotions: Dictionary = {}


func make_instance() -> ItemData:
	var instance := super.make_instance() as SoulData
	instance.emotions = emotions.duplicate()
	return instance


func max_range() -> float:
	var best := float(base_attributes.get(SoulAttrKeys.RANGE, base_attributes.get(String(SoulAttrKeys.RANGE), 0.0)))
	for ab in abilities:
		if ab == null:
			continue
		best = maxf(best, ab.max_range)
		for act in ab.actions:
			if act != null:
				best = maxf(best, act.max_range)
	return best


func size_tag() -> StringName:
	for tag in SIZE_TAGS:
		if tags.has(tag):
			return tag
	return &""


func collect_problems() -> Array[String]:
	var problems: Array[String] = []
	for type in types:
		if not _is_prefixed_tag(type, "Soul.types."):
			problems.append("魂灵 %s 的类型应为 Soul.types.<PascalName>：%s" % [content_id, type])
	var size_count := 0
	for tag in tags:
		if not _is_prefixed_tag(tag, "Soul.tags."):
			problems.append("魂灵 %s 的标签应为 Soul.tags.<PascalName>：%s" % [content_id, tag])
		if SIZE_TAGS.has(tag):
			size_count += 1
	if size_count != 1:
		problems.append("魂灵 %s 必须且只能带一个尺寸标签（Small/Medium/Large）：实际 %d 个" % [content_id, size_count])
	for raw_key in base_attributes:
		var attr_key := StringName(String(raw_key))
		if not SoulAttrKeys.is_known(attr_key):
			problems.append("魂灵 %s 的 base_attributes 包含未知属性键：%s" % [content_id, attr_key])
	var checked_effects: Dictionary = {}
	for index in abilities.size():
		var ab := abilities[index]
		var ab_no := index + 1
		if ab == null:
			problems.append("魂灵 %s 的第 %d 条能力为空" % [content_id, ab_no])
			continue
		if ab.max_range < 0.0:
			problems.append("魂灵 %s 的能力 max_range 不能为负：%.1f" % [content_id, ab.max_range])
		if ab.triggers.is_empty():
			problems.append("魂灵 %s 的第 %d 条能力缺少触发事件" % [content_id, ab_no])
		for tag in ab.triggers:
			_check_tag(problems, tag, "Event.", "魂灵 %s 的 ability.triggers" % content_id)
		_collect_filter_problems(problems, ab.trigger_filter, content_id)
		for prereq in ab.prereqs:
			if prereq != null:
				_collect_filter_problems(problems, prereq.filter, content_id)
		if ab.actions.is_empty():
			problems.append("魂灵 %s 的第 %d 条能力没有任何动作" % [content_id, ab_no])
		for act in ab.actions:
			if act == null:
				problems.append("魂灵 %s 的第 %d 条能力包含空动作" % [content_id, ab_no])
				continue
			if act.max_range < 0.0:
				problems.append("魂灵 %s 的动作 max_range 不能为负：%.1f" % [content_id, act.max_range])
			if act.unit_count < 0 or act.soul_count < 0:
				problems.append("魂灵 %s 的动作目标数不能为负" % content_id)
			_collect_filter_problems(problems, act.soul_filter, content_id)
			_check_tag(problems, act.hit_cue_tag, "Cue.", "魂灵 %s 的 action.hit_cue_tag" % content_id)
			if act.custom_effect != null:
				collect_effect_problems(problems, act.custom_effect, content_id, checked_effects)
	for aura in auras:
		if aura != null:
			collect_aura_problems(problems, aura, content_id)
	return problems


static func collect_aura_problems(problems: Array[String], aura: SoulAura, owner_id: StringName) -> void:
	if aura.target_attr == &"" or not SoulAttrKeys.is_known(aura.target_attr):
		problems.append("%s 的光环 target_attr 不合法：%s" % [owner_id, aura.target_attr])
	_collect_filter_problems(problems, aura.target_filter, owner_id)
	_collect_filter_problems(problems, aura.count_filter, owner_id)
	for prereq in aura.prereqs:
		if prereq != null:
			_collect_filter_problems(problems, prereq.filter, owner_id)


static func collect_effect_problems(
	problems: Array[String],
	effect: GameplayEffect,
	owner_id: StringName,
	checked_effects: Dictionary
) -> void:
	if effect == null:
		return
	var effect_id := effect.get_instance_id()
	if checked_effects.has(effect_id):
		return
	checked_effects[effect_id] = true
	for tag in effect.granted_tags:
		_check_tag(problems, tag, "", "效果 %s 的 granted_tags" % owner_id)
	for tag in effect.remove_effects_with_tags:
		_check_tag(problems, tag, "", "效果 %s 的 remove_effects_with_tags" % owner_id)
	for tag in effect.application_cue_tags:
		_check_tag(problems, tag, "Cue.", "效果 %s 的 application_cue_tags" % owner_id)
	for tag in effect.persistent_cue_tags:
		_check_tag(problems, tag, "Cue.", "效果 %s 的 persistent_cue_tags" % owner_id)
	for tag in effect.periodic_cue_tags:
		_check_tag(problems, tag, "Cue.", "效果 %s 的 periodic_cue_tags" % owner_id)
	for tag in effect.removal_cue_tags:
		_check_tag(problems, tag, "Cue.", "效果 %s 的 removal_cue_tags" % owner_id)
	for tag in effect.event_tags:
		_check_tag(problems, tag, "Event.", "效果 %s 的 event_tags" % owner_id)
	for execution in effect.executions:
		_collect_execution_problems(problems, execution, owner_id)
	for overflow in effect.overflow_effects:
		if overflow != null:
			collect_effect_problems(problems, overflow, owner_id, checked_effects)


static func _collect_execution_problems(problems: Array[String], execution: Variant, owner_id: StringName) -> void:
	if execution is StatusApplyExecution:
		var status := execution as StatusApplyExecution
		if not StatusText.NAMES.has(status.attribute_name):
			problems.append("效果 %s 的 StatusApplyExecution.attribute_name 不合法：%s（应为 burn / poison / regen）" % [owner_id, status.attribute_name])
		if status.base_amount < 0.0:
			problems.append("效果 %s 的 StatusApplyExecution.base_amount 不能为负：%s" % [owner_id, status.base_amount])
	elif execution is SoulDamageExecution:
		var damage := execution as SoulDamageExecution
		if damage.base_damage < 0.0:
			problems.append("效果 %s 的伤害执行 base_damage 不能为负：%s" % [owner_id, damage.base_damage])
	elif execution is HealExecution:
		var heal := execution as HealExecution
		if heal.base_heal < 0.0:
			problems.append("效果 %s 的 HealExecution.base_heal 不能为负：%s" % [owner_id, heal.base_heal])
		if heal.cleanse_ratio < 0.0 or heal.cleanse_ratio > 1.0:
			problems.append("效果 %s 的 HealExecution.cleanse_ratio 必须在 0～1：%s" % [owner_id, heal.cleanse_ratio])
	elif execution is ShieldExecution:
		var shield := execution as ShieldExecution
		if shield.base_shield < 0.0:
			problems.append("效果 %s 的 ShieldExecution.base_shield 不能为负：%s" % [owner_id, shield.base_shield])


static func _collect_filter_problems(problems: Array[String], filter: SoulFilter, owner_id: StringName) -> void:
	if filter == null:
		return
	for t in filter.required_types:
		if not _is_prefixed_tag(t, "Soul.types."):
			problems.append("%s 过滤器 required_types 应为 Soul.types.<PascalName>：%s" % [owner_id, t])
	for t in filter.any_types:
		if not _is_prefixed_tag(t, "Soul.types."):
			problems.append("%s 过滤器 any_types 应为 Soul.types.<PascalName>：%s" % [owner_id, t])
	for tag in filter.required_tags:
		if not _is_prefixed_tag(tag, "Soul.tags."):
			problems.append("%s 过滤器 required_tags 应为 Soul.tags.<PascalName>：%s" % [owner_id, tag])
	for tag in filter.excluded_tags:
		if not _is_prefixed_tag(tag, "Soul.tags."):
			problems.append("%s 过滤器 excluded_tags 应为 Soul.tags.<PascalName>：%s" % [owner_id, tag])
	for child in filter.children:
		_collect_filter_problems(problems, child, owner_id)


static func _check_tag(problems: Array[String], tag: StringName, required_prefix: String, context: String) -> void:
	if tag.is_empty():
		return
	var text := String(tag)
	if not _is_valid_tag(text):
		problems.append("%s 不是合法 GAS 标签：%s" % [context, text])
		return
	if not required_prefix.is_empty() and not text.begins_with(required_prefix):
		problems.append("%s 应以 %s 开头：%s" % [context, required_prefix, text])


static func _is_prefixed_tag(value: StringName, prefix: String) -> bool:
	var text := String(value)
	return text.begins_with(prefix) and _is_valid_tag(text.trim_prefix(prefix))


static func _is_valid_tag(text: String) -> bool:
	if text.is_empty():
		return false
	for seg in text.split("."):
		if seg.is_empty():
			return false
		var first := seg.unicode_at(0)
		var is_upper := first >= 65 and first <= 90
		var is_lower := first >= 97 and first <= 122
		if not is_upper and not is_lower:
			return false
	return true
