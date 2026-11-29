class_name SoulFilter
extends Resource

enum Logic {
	ALL,
	ANY,
}

enum PositionScope {
	ANY,
	SELF,
	OTHER,
	ADJACENT,
	LEFT,
	RIGHT,
	SAME_VESSEL,
	DIFFERENT_VESSEL,
}

## 子过滤器的组合逻辑（ALL = AND，ANY = OR）
@export var logic: Logic = Logic.ALL
## 取反最终匹配结果
@export var negate: bool = false
## 相对于来源魂灵的槽位位置约束
@export var position_scope: PositionScope = PositionScope.ANY
## 必须全部具备的魂灵类型（SoulData.types）
@export var required_types: Array[StringName] = []
## 至少具备其一的魂灵类型（SoulData.types）
@export var any_types: Array[StringName] = []
## 必须全部具备的魂灵标签（SoulData.tags）
@export var required_tags: Array[StringName] = []
## 禁止具备的魂灵标签（SoulData.tags）
@export var excluded_tags: Array[StringName] = []
## 仅匹配带主动冷却（cooldown_max > 0）的魂灵
@export var require_active_cooldown: bool = false
## 可选属性下限筛选键；留空表示不检查属性
@export var min_attr_key: StringName = &""
## 属性下限值（配合 min_attr_key 使用）
@export var min_attr_value: float = 0.0
## 可嵌套组合的子过滤器
@export var children: Array[SoulFilter] = []


func matches(candidate: Variant, source: Variant = null) -> bool:
	var matched := _evaluate_raw(candidate, source)
	return (not matched) if negate else matched


func _evaluate_raw(candidate: Variant, source: Variant) -> bool:
	if candidate == null:
		return false
	if not _matches_position(candidate, source):
		return false
	var soul_data := _extract_soul(candidate)
	if not _matches_types_and_tags(soul_data):
		return false
	if require_active_cooldown and _extract_attr(candidate, SoulAttrKeys.COOLDOWN_MAX) <= 0.0:
		return false
	if min_attr_key != &"" and _extract_attr(candidate, min_attr_key) < min_attr_value:
		return false
	if not children.is_empty():
		return _matches_children(candidate, source)
	return true


func _matches_position(candidate: Variant, source: Variant) -> bool:
	match position_scope:
		PositionScope.ANY:
			return true
		PositionScope.SELF:
			return source != null and candidate == source
		PositionScope.OTHER:
			return source == null or candidate != source
		PositionScope.ADJACENT:
			return _is_adjacent(candidate, source)
		PositionScope.LEFT:
			return _is_left_of(candidate, source)
		PositionScope.RIGHT:
			return _is_right_of(candidate, source)
		PositionScope.SAME_VESSEL:
			return _same_container(candidate, source)
		PositionScope.DIFFERENT_VESSEL:
			return source != null and not _same_container(candidate, source)
	return true


func _matches_types_and_tags(soul_data: SoulData) -> bool:
	if soul_data == null:
		return (
			required_types.is_empty()
			and any_types.is_empty()
			and required_tags.is_empty()
		)
	for type_tag in required_types:
		if not soul_data.types.has(type_tag):
			return false
	if not any_types.is_empty():
		var has_any := false
		for type_tag in any_types:
			if soul_data.types.has(type_tag):
				has_any = true
				break
		if not has_any:
			return false
	for tag in required_tags:
		if not soul_data.tags.has(tag):
			return false
	for tag in excluded_tags:
		if soul_data.tags.has(tag):
			return false
	return true


func _matches_children(candidate: Variant, source: Variant) -> bool:
	if logic == Logic.ALL:
		for child in children:
			if child != null and not child.matches(candidate, source):
				return false
		return true
	for child in children:
		if child != null and child.matches(candidate, source):
			return true
	return false


static func _extract_soul(entry: Variant) -> SoulData:
	if entry is SoulData:
		return entry as SoulData
	if entry is Object:
		var raw: Variant = (entry as Object).get("soul")
		if raw is SoulData:
			return raw as SoulData
	return null


static func _extract_attr(entry: Variant, key: StringName) -> float:
	if entry is Object:
		var obj := entry as Object
		var attrs: Variant = obj.get("attributes")
		if attrs is Object and (attrs as Object).has_method("get_value"):
			return float((attrs as Object).call("get_value", key))
	return 0.0


static func _extract_slot(entry: Variant) -> Object:
	if entry is Object:
		var raw: Variant = (entry as Object).get("slot")
		if raw is Object:
			return raw as Object
	return null


static func _same_container(a: Variant, b: Variant) -> bool:
	var slot_a := _extract_slot(a)
	var slot_b := _extract_slot(b)
	if slot_a == null or slot_b == null:
		return false
	return String(slot_a.get("container_name")) == String(slot_b.get("container_name"))


static func _is_left_of(candidate: Variant, source: Variant) -> bool:
	if not _same_container(candidate, source):
		return false
	var slot_c := _extract_slot(candidate)
	var slot_s := _extract_slot(source)
	var c_col := int(slot_c.get("column"))
	var c_w := int(slot_c.get("width"))
	var s_col := int(slot_s.get("column"))
	return c_col + c_w == s_col


static func _is_right_of(candidate: Variant, source: Variant) -> bool:
	if not _same_container(candidate, source):
		return false
	var slot_c := _extract_slot(candidate)
	var slot_s := _extract_slot(source)
	var c_col := int(slot_c.get("column"))
	var s_col := int(slot_s.get("column"))
	var s_w := int(slot_s.get("width"))
	return c_col == s_col + s_w


static func _is_adjacent(candidate: Variant, source: Variant) -> bool:
	return _is_left_of(candidate, source) or _is_right_of(candidate, source)
