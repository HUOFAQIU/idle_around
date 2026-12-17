class_name SoulAuraCtx
extends RefCounted

var source: Variant
var board: Array = []
var on_board: bool = true
var weather: WeatherDef


static func _normalize_type(type_tag: StringName) -> StringName:
	var text := String(type_tag)
	if text.begins_with("Soul.types."):
		return type_tag
	return StringName("Soul.types." + text)


static func _normalize_tag(tag: StringName) -> StringName:
	var text := String(tag)
	if text.begins_with("Soul.tags."):
		return tag
	return StringName("Soul.tags." + text)


static func _attrs_of(entry: Variant) -> SoulAttributes:
	if entry is Object:
		var raw: Variant = (entry as Object).get("attributes")
		if raw is SoulAttributes:
			return raw as SoulAttributes
	return null


static func soul_of(entry: Variant) -> SoulData:
	if entry is SoulRuntime:
		return (entry as SoulRuntime).combat_soul
	if entry is SoulData:
		return entry as SoulData
	if entry is Object:
		var raw: Variant = (entry as Object).get("soul")
		if raw is SoulData:
			return raw as SoulData
	return null


static func _slot_of(entry: Variant) -> Object:
	if entry is Object:
		var raw: Variant = (entry as Object).get("slot")
		if raw is Object:
			return raw as Object
	return null


static func _container_of(entry: Variant) -> String:
	var slot := _slot_of(entry)
	return String(slot.get("container_name")) if slot != null else ""


static func _same_container(a: Variant, b: Variant) -> bool:
	var name_a := _container_of(a)
	var name_b := _container_of(b)
	return not name_a.is_empty() and name_a == name_b


static func _is_left_of(candidate: Variant, target: Variant) -> bool:
	if not _same_container(candidate, target):
		return false
	var slot_c := _slot_of(candidate)
	var slot_t := _slot_of(target)
	return int(slot_c.get("column")) + int(slot_c.get("width")) == int(slot_t.get("column"))


static func _is_right_of(candidate: Variant, target: Variant) -> bool:
	if not _same_container(candidate, target):
		return false
	var slot_c := _slot_of(candidate)
	var slot_t := _slot_of(target)
	return int(slot_c.get("column")) == int(slot_t.get("column")) + int(slot_t.get("width"))


static func _is_adjacent(candidate: Variant, target: Variant) -> bool:
	return _is_left_of(candidate, target) or _is_right_of(candidate, target)


func _init(
		p_source: Variant = null,
		p_board: Array = [],
		p_on_board: bool = true,
		p_weather: WeatherDef = null
) -> void:
	source = p_source
	board = p_board
	on_board = p_on_board
	weather = p_weather


func weather_id() -> StringName:
	return weather.content_id if weather != null else &""


func is_weather(id: StringName) -> bool:
	return weather != null and weather.content_id == id


func has_weather_tag(tag: StringName) -> bool:
	return weather != null and weather.has_tag(tag)


func self_attrs() -> SoulAttributes:
	return _attrs_of(source)


func self_pre_derived(attr_key: StringName, fallback: float = 0.0) -> float:
	var attrs := _attrs_of(source)
	return attrs.get_pre_derived(attr_key, fallback) if attrs != null else fallback


func pre_derived(entry: Variant, attr_key: StringName, fallback: float = 0.0) -> float:
	var attrs := _attrs_of(entry)
	return attrs.get_pre_derived(attr_key, fallback) if attrs != null else fallback


func all_entries() -> Array:
	if not on_board:
		return []
	var result: Array = []
	for entry in board:
		if entry != null:
			result.append(entry)
	return result


func others() -> Array:
	if not on_board:
		return []
	var result: Array = []
	for entry in board:
		if entry != null and entry != source:
			result.append(entry)
	return result


func same_vessel(include_self: bool = true) -> Array:
	if not on_board or source == null:
		return []
	var result: Array = []
	for entry in board:
		if entry == null:
			continue
		if not include_self and entry == source:
			continue
		if _same_container(entry, source):
			result.append(entry)
	return result


func container_entries(container_name: String) -> Array:
	if not on_board or container_name.is_empty():
		return []
	var result: Array = []
	for entry in board:
		if entry != null and _container_of(entry) == container_name:
			result.append(entry)
	return result


func adjacent() -> Array:
	if not on_board or source == null:
		return []
	var result: Array = []
	for entry in board:
		if entry != null and _is_adjacent(entry, source):
			result.append(entry)
	return result


func left() -> Variant:
	if not on_board or source == null:
		return null
	for entry in board:
		if entry != null and _is_left_of(entry, source):
			return entry
	return null


func right() -> Variant:
	if not on_board or source == null:
		return null
	for entry in board:
		if entry != null and _is_right_of(entry, source):
			return entry
	return null


func has_type(entry: Variant, type_tag: StringName) -> bool:
	var soul := soul_of(entry)
	if soul == null:
		return false
	return soul.types.has(_normalize_type(type_tag))


func has_tag(entry: Variant, tag: StringName) -> bool:
	var soul := soul_of(entry)
	if soul == null:
		return false
	return soul.tags.has(_normalize_tag(tag))


func count_type(type_tag: StringName) -> int:
	if not on_board:
		return 0
	var norm := _normalize_type(type_tag)
	var total: int = 0
	for entry in board:
		var soul := soul_of(entry)
		if soul != null and soul.types.has(norm):
			total += 1
	return total


func count_tag(tag: StringName) -> int:
	if not on_board:
		return 0
	var norm := _normalize_tag(tag)
	var total: int = 0
	for entry in board:
		var soul := soul_of(entry)
		if soul != null and soul.tags.has(norm):
			total += 1
	return total


func count_matching(predicate: Callable) -> int:
	if not on_board or not predicate.is_valid():
		return 0
	var total: int = 0
	for entry in board:
		if entry != null and bool(predicate.call(entry)):
			total += 1
	return total


func add_self(attr_key: StringName, delta: float) -> void:
	add_to(source, attr_key, delta)


func mul_self(attr_key: StringName, ratio: float) -> void:
	mul_to(source, attr_key, ratio)


func add_derived(attr_key: StringName, delta: float) -> void:
	add_derived_to(source, attr_key, delta)


func add_to(entry: Variant, attr_key: StringName, delta: float) -> void:
	if is_zero_approx(delta):
		return
	var attrs := _attrs_of(entry)
	if attrs != null:
		attrs.add_aura_add(attr_key, delta)


func mul_to(entry: Variant, attr_key: StringName, ratio: float) -> void:
	if is_zero_approx(ratio):
		return
	var attrs := _attrs_of(entry)
	if attrs != null:
		attrs.add_aura_mul(attr_key, ratio)


func add_derived_to(entry: Variant, attr_key: StringName, delta: float) -> void:
	if is_zero_approx(delta):
		return
	var attrs := _attrs_of(entry)
	if attrs != null:
		attrs.add_aura_derived(attr_key, delta)


func set_var(key: StringName, value: Variant) -> void:
	if not (source is Object):
		return
	var obj := source as Object
	var vars: Variant = obj.get("tooltip_vars")
	if vars is Dictionary:
		(vars as Dictionary)[key] = value
