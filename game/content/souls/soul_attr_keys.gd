class_name SoulAttrKeys
extends RefCounted

const COOLDOWN_MAX: StringName = &"cooldown_max"
const MULTICAST: StringName = &"multicast"
const DAMAGE: StringName = &"damage"
const BURN: StringName = &"burn"
const POISON: StringName = &"poison"
const SHIELD: StringName = &"shield"
const HEAL: StringName = &"heal"
const REGEN: StringName = &"regen"
const CRIT_CHANCE: StringName = &"crit_chance"
const CRIT_MULTIPLIER: StringName = &"crit_multiplier"
const MAX_HEALTH: StringName = &"max_health"
const CHARGE: StringName = &"charge"
const HASTE: StringName = &"haste"
const SLOW: StringName = &"slow"
const FREEZE: StringName = &"freeze"
const SWIFT: StringName = &"swift"
const SLUGGISH: StringName = &"sluggish"
const RANGE: StringName = &"range"
const SLOW_RESIST: StringName = &"slow_resist"
const FREEZE_RESIST: StringName = &"freeze_resist"
const CUSTOM_0: StringName = &"custom_0"
const CUSTOM_1: StringName = &"custom_1"
const CUSTOM_2: StringName = &"custom_2"

const MIN_ACTIVE_COOLDOWN: float = 1.0
const DEFAULT_CRIT_MULTIPLIER: float = 2.0

const ALL_KEYS: Array[StringName] = [
	COOLDOWN_MAX,
	MULTICAST,
	DAMAGE,
	BURN,
	POISON,
	SHIELD,
	HEAL,
	REGEN,
	CRIT_CHANCE,
	CRIT_MULTIPLIER,
	MAX_HEALTH,
	CHARGE,
	HASTE,
	SLOW,
	FREEZE,
	SWIFT,
	SLUGGISH,
	RANGE,
	SLOW_RESIST,
	FREEZE_RESIST,
	CUSTOM_0,
	CUSTOM_1,
	CUSTOM_2,
]

const DISPLAY_NAMES: Dictionary = {
	COOLDOWN_MAX: "冷却",
	MULTICAST: "多重触发",
	DAMAGE: "伤害",
	BURN: "灼烧",
	POISON: "剧毒",
	SHIELD: "护盾",
	HEAL: "治疗",
	REGEN: "生命再生",
	CRIT_CHANCE: "暴击率",
	CRIT_MULTIPLIER: "暴击倍率",
	MAX_HEALTH: "最大生命",
	CHARGE: "充能",
	HASTE: "加速",
	SLOW: "减速",
	FREEZE: "冻结",
	SWIFT: "迅捷",
	SLUGGISH: "迟缓",
	RANGE: "射程",
	SLOW_RESIST: "减速抗性",
	FREEZE_RESIST: "冻结抗性",
	CUSTOM_0: "自定义0",
	CUSTOM_1: "自定义1",
	CUSTOM_2: "自定义2",
}

const EMOTION_TO_ATTR: Dictionary = {
	&"cooldown": COOLDOWN_MAX,
	&"cast_times": MULTICAST,
	&"damage": DAMAGE,
	&"burn": BURN,
	&"poison": POISON,
	&"shield": SHIELD,
	&"heal": HEAL,
	&"regen": REGEN,
	&"crit_chance": CRIT_CHANCE,
	&"max_health": MAX_HEALTH,
	&"charge": CHARGE,
	&"haste": HASTE,
	&"slow": SLOW,
	&"freeze": FREEZE,
	&"swift": SWIFT,
	&"sluggish": SLUGGISH,
}


static func is_known(key: StringName) -> bool:
	return ALL_KEYS.has(key)


static func display_name(key: StringName) -> String:
	return String(DISPLAY_NAMES.get(key, String(key)))


static func from_emotion(emotion_id: StringName) -> StringName:
	return EMOTION_TO_ATTR.get(emotion_id, &"") as StringName


static func clamp_value(key: StringName, raw: float, base_value: float = 0.0) -> float:
	match key:
		COOLDOWN_MAX:
			if base_value <= 0.0 and raw <= 0.0:
				return 0.0
			return maxf(raw, MIN_ACTIVE_COOLDOWN)
		MULTICAST:
			return maxf(floorf(raw), 1.0)
		CRIT_CHANCE:
			return clampf(raw, 0.0, 100.0)
		CRIT_MULTIPLIER:
			return maxf(raw, 1.0)
		SLOW_RESIST, FREEZE_RESIST:
			return clampf(raw, 0.0, 100.0)
		CUSTOM_0, CUSTOM_1, CUSTOM_2:
			return raw
		_:
			return maxf(raw, 0.0)
