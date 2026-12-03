@tool
class_name CombatEffectDef
extends Resource

enum Policy {
	INSTANT = 0,
	DURATION = 1,
	INFINITE = 2,
}

enum StackingPolicy {
	NONE = 0,
	REFRESH_DURATION = 1,
}

enum Kind {
	NONE = 0,
	DEAL_DAMAGE = 1,
	HEAL = 2,
	GAIN_SHIELD = 3,
	APPLY_STATUS = 4,
	BURN_TICK = 5,
	POISON_TICK = 6,
	REGEN_TICK = 7,
}

## 持续策略：INSTANT 瞬发 / DURATION 限时 / INFINITE 永久
@export var policy: Policy = Policy.INSTANT
## 叠层策略：NONE 独立 / REFRESH_DURATION 刷新时长
@export var stacking_policy: StackingPolicy = StackingPolicy.NONE
## 内置结算类型（瞬发伤害/治疗/护盾/状态施加/周期跳动）
@export var kind: Kind = Kind.NONE
## 限时效果持续秒数
@export var duration: float = 0.0
## 周期效果跳动间隔（秒）
@export var period: float = 0.0
## 最大叠加层数
@export var max_stacks: int = 1
## APPLY_STATUS 时写入的状态属性名（burn / poison / regen）
@export var attribute_name: String = ""
## 兜底基础数值（未传技能数值时生效；周期跳动时为每层单跳系数）
@export var base_amount: float = 0.0
## BURN_TICK 每跳衰减比例
@export_range(0.0, 1.0, 0.01) var decay_rate: float = 0.03
## HEAL 净化灼烧/剧毒的比例
@export_range(0.0, 1.0, 0.01) var cleanse_ratio: float = 0.05
## 属性修改器列表
@export var modifiers: Array[CombatStatModifier] = []
## 效果生效期间赋予目标的标签
@export var granted_tags: Array[StringName] = []
## 生效瞬间触发的视觉 Cue 标签
@export var application_cue_tags: Array[StringName] = []
## 持续期间关联的视觉 Cue 标签
@export var persistent_cue_tags: Array[StringName] = []
## 周期跳动时触发的视觉 Cue 标签
@export var periodic_cue_tags: Array[StringName] = []
## 效果移除时触发的视觉 Cue 标签
@export var removal_cue_tags: Array[StringName] = []


func is_periodic_status_tick() -> bool:
	return (
		kind == Kind.BURN_TICK
		or kind == Kind.POISON_TICK
		or kind == Kind.REGEN_TICK
	)


func status_attribute() -> String:
	match kind:
		Kind.BURN_TICK:
			return "burn"
		Kind.POISON_TICK:
			return "poison"
		Kind.REGEN_TICK:
			return "regen"
		Kind.APPLY_STATUS:
			return attribute_name
		_:
			return ""


func remove_when_zero() -> bool:
	return kind == Kind.BURN_TICK or kind == Kind.POISON_TICK


func status_display_name() -> String:
	var attr := status_attribute()
	if attr.is_empty():
		return ""
	return StatusText.display_name(attr)


func log_color() -> String:
	var attr := status_attribute()
	if attr.is_empty():
		return "white"
	return StatusText.log_color(attr)
