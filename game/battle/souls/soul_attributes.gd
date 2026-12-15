class_name SoulAttributes
extends RefCounted

var _base: Dictionary = {}
var _mod_add: Dictionary = {}
var _mod_mul: Dictionary = {}
var _aura_add: Dictionary = {}
var _aura_mul: Dictionary = {}
var _aura_derived: Dictionary = {}


func set_base(key: StringName, value: float) -> void:
	_base[key] = value


func set_base_dict(values: Dictionary) -> void:
	for raw_key in values:
		var key := StringName(String(raw_key))
		_base[key] = float(values[raw_key])


func get_base(key: StringName, fallback: float = 0.0) -> float:
	return float(_base.get(key, fallback))


func has_key(key: StringName) -> bool:
	return (
			_base.has(key)
			or _mod_add.has(key)
			or _mod_mul.has(key)
			or _aura_add.has(key)
			or _aura_mul.has(key)
			or _aura_derived.has(key)
	)


func keys() -> Array[StringName]:
	var seen: Dictionary = {}
	for dict in [_base, _mod_add, _mod_mul, _aura_add, _aura_mul, _aura_derived]:
		for k in dict:
			seen[k] = true
	var result: Array[StringName] = []
	for k in seen:
		result.append(k as StringName)
	return result


func add_mod(key: StringName, delta: float) -> void:
	if is_zero_approx(delta):
		return
	_mod_add[key] = float(_mod_add.get(key, 0.0)) + delta


func add_mod_mul(key: StringName, delta_ratio: float) -> void:
	if is_zero_approx(delta_ratio):
		return
	_mod_mul[key] = float(_mod_mul.get(key, 0.0)) + delta_ratio


func clear_mods() -> void:
	_mod_add.clear()
	_mod_mul.clear()


func clear_aura() -> void:
	_aura_add.clear()
	_aura_mul.clear()
	_aura_derived.clear()


func add_aura_add(key: StringName, delta: float) -> void:
	if is_zero_approx(delta):
		return
	_aura_add[key] = float(_aura_add.get(key, 0.0)) + delta


func add_aura_mul(key: StringName, delta_ratio: float) -> void:
	if is_zero_approx(delta_ratio):
		return
	_aura_mul[key] = float(_aura_mul.get(key, 0.0)) + delta_ratio


func add_aura_derived(key: StringName, delta: float) -> void:
	if is_zero_approx(delta):
		return
	_aura_derived[key] = float(_aura_derived.get(key, 0.0)) + delta


func get_pre_derived(key: StringName, fallback: float = 0.0) -> float:
	if not has_key(key):
		return fallback
	var base_val := float(_base.get(key, 0.0))
	var add_total := float(_mod_add.get(key, 0.0)) + float(_aura_add.get(key, 0.0))
	var mul_total := maxf(0.0, 1.0 + float(_mod_mul.get(key, 0.0)) + float(_aura_mul.get(key, 0.0)))
	var raw := (base_val + add_total) * mul_total
	return SoulAttrKeys.clamp_value(key, raw, base_val)


func get_value(key: StringName, fallback: float = 0.0) -> float:
	if not has_key(key):
		return fallback
	var base_val := float(_base.get(key, 0.0))
	var add_total := float(_mod_add.get(key, 0.0)) + float(_aura_add.get(key, 0.0))
	var mul_total := maxf(0.0, 1.0 + float(_mod_mul.get(key, 0.0)) + float(_aura_mul.get(key, 0.0)))
	var derived_total := float(_aura_derived.get(key, 0.0))
	var raw := (base_val + add_total) * mul_total + derived_total
	return SoulAttrKeys.clamp_value(key, raw, base_val)


func get_int(key: StringName, fallback: int = 0) -> int:
	if not has_key(key):
		return fallback
	return int(roundf(get_value(key, float(fallback))))


func seed_from_soul(soul: SoulData, defaults: Dictionary = {}) -> void:
	_base.clear()
	set_base_dict(defaults)
	if soul != null:
		for raw_id in soul.emotion_ranges:
			var emotion_id := StringName(String(raw_id))
			var attr_key := SoulAttrKeys.from_emotion(emotion_id)
			if attr_key == &"":
				continue
			_seed_emotion(soul, emotion_id, attr_key)
	if not _base.has(SoulAttrKeys.CRIT_MULTIPLIER):
		_base[SoulAttrKeys.CRIT_MULTIPLIER] = SoulAttrKeys.DEFAULT_CRIT_MULTIPLIER
	if (
			float(_base.get(SoulAttrKeys.COOLDOWN_MAX, 0.0)) > 0.0
			and not _base.has(SoulAttrKeys.MULTICAST)
	):
		_base[SoulAttrKeys.MULTICAST] = 1.0


func _seed_emotion(soul: SoulData, emotion_id: StringName, attr_key: StringName) -> void:
	if emotion_id == SoulEmotion.DAMAGE:
		var dmg := SoulEmotionValues.damage_base(soul)
		if dmg >= 0.0:
			_base[attr_key] = dmg
	elif emotion_id == SoulEmotion.COOLDOWN:
		var cd := SoulEmotionValues.cooldown_seconds(soul)
		if cd >= 0.0:
			_base[attr_key] = cd
	elif emotion_id == SoulEmotion.CAST_TIMES:
		var casts := SoulEmotionValues.cast_times(soul)
		if casts > 0:
			_base[attr_key] = float(casts)
	elif soul.stepped_emotions().has(emotion_id):
		_base[attr_key] = float(SoulEmotionValues.stepped_int(soul, emotion_id))
	else:
		_base[attr_key] = SoulEmotionValues.value(soul, emotion_id)


func snapshot() -> Dictionary:
	var out: Dictionary = {}
	for key in keys():
		out[String(key)] = get_value(key)
	return out
