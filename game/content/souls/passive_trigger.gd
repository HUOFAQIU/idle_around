class_name PassiveTrigger extends Resource

enum TargetScope {
	EVENT_TARGET,
	SELF,
	ALL_ENEMIES,
}

const EVENT_SPECS: Array[Dictionary] = [
	{
		"tag": GameplayTags.Event_Movement_UnitMoved,
		"label": "敌方移动",
		"ability_tag": GameplayTags.Skill_Trigger_Movement,
		"global_listener": true,
	},
	{
		"tag": GameplayTags.Event_Health_BelowPercent,
		"label": "生命低于比例",
		"ability_tag": GameplayTags.Skill_Trigger_Health,
		"global_listener": false,
	},
	{
		"tag": GameplayTags.Event_Combat_SoulUsed,
		"label": "其他魂灵被使用",
		"ability_tag": GameplayTags.Skill_Trigger_SoulUsed,
		"global_listener": false,
	},
	{
		"tag": GameplayTags.Event_Combat_FreezeApplied,
		"label": "冻结施加",
		"ability_tag": GameplayTags.Skill_Trigger_Freeze,
		"global_listener": true,
	},
	{
		"tag": GameplayTags.Event_Combat_SlowApplied,
		"label": "减速施加",
		"ability_tag": GameplayTags.Skill_Trigger_Slow,
		"global_listener": true,
	},
	{
		"tag": GameplayTags.Event_Combat_DamageDealt,
		"label": "造成伤害",
		"ability_tag": GameplayTags.Skill_Trigger_Damage,
		"global_listener": false,
	},
	{
		"tag": GameplayTags.Event_Combat_EnemyKilled,
		"label": "击杀敌人",
		"ability_tag": GameplayTags.Skill_Trigger_Kill,
		"global_listener": true,
	},
	{
		"tag": GameplayTags.Event_Combat_HasteApplied,
		"label": "施加加速",
		"ability_tag": GameplayTags.Skill_Trigger_Haste,
		"global_listener": false,
	},
	{
		"tag": GameplayTags.Event_Combat_PoisonApplied,
		"label": "施加剧毒",
		"ability_tag": GameplayTags.Skill_Trigger_Poison,
		"global_listener": false,
	},
	{
		"tag": GameplayTags.Event_Combat_BurnApplied,
		"label": "施加灼烧",
		"ability_tag": GameplayTags.Skill_Trigger_Burn,
		"global_listener": false,
	},
	{
		"tag": GameplayTags.Event_Combat_ShieldGained,
		"label": "获得护盾",
		"ability_tag": GameplayTags.Skill_Trigger_Shield,
		"global_listener": false,
	},
	{
		"tag": GameplayTags.Event_Combat_HealApplied,
		"label": "获得治疗",
		"ability_tag": GameplayTags.Skill_Trigger_Heal,
		"global_listener": false,
	},
]

## 触发事件标签（GAS GameplayEvent）
@export_custom(PROPERTY_HINT_NONE, "gas::tag") var event_tag: StringName = &"Event.Movement.UnitMoved"
## 本触发器施加效果时传入的数值（例如 8 层灼烧）
@export var magnitude: float = 0.0
## 触发时按顺序施加的效果
@export var effects: Array[GameplayEffect] = []
## 触发时按顺序执行的技能步骤（可复用 UnitSkillStep / SoulSkillStep）
@export var steps: Array[SkillStep] = []
## 触发效果施加的持续秒数；0 = 使用效果资源自己的 duration
@export_range(0.0, 60.0, 0.1) var effect_duration: float = 0.0

## 生命值事件：严格低于该比例时触发（0~1）
@export_range(0.0, 1.0, 0.01) var threshold_ratio: float = 0.5
@export var target_scope: TargetScope = TargetScope.EVENT_TARGET
## 触发效果的最大生效距离（连续逻辑距离，贴边判定）；0 = 不限
@export_range(0.0, 2000.0, 1.0) var max_range: float = 0.0
## 每场战斗只触发一次（半血这类一次性事件用）
@export var once_per_battle: bool = false
## 触发时给来源魂灵技能充能的秒数；0 = 不充能
@export_range(0.0, 60.0, 0.1) var charge_source_seconds: float = 0.0
## 被使用的魂灵必须带齐这些类型；空 = 不限
@export var required_soul_types: Array[StringName] = []
## 被使用的魂灵必须与本魂灵在同一魂器容器内、左右紧邻
@export var require_adjacent: bool = false
## 造成伤害事件：仅暴击时触发
@export var require_crit: bool = false
## 造成伤害事件：默认忽略灼烧/剧毒等周期 DoT 伤害
@export var ignore_dot: bool = true
## 触发日志里显示的名字；留空则不写触发日志
@export var trigger_name: String = ""


static func all_event_tags() -> Array[StringName]:
	var result: Array[StringName] = []
	for spec in EVENT_SPECS:
		result.append(spec["tag"] as StringName)
	return result


static func global_listener_tags() -> Array[StringName]:
	var result: Array[StringName] = []
	for spec in EVENT_SPECS:
		if bool(spec.get("global_listener", false)):
			result.append(spec["tag"] as StringName)
	return result


static func event_label(tag: StringName) -> String:
	for spec in EVENT_SPECS:
		if (spec["tag"] as StringName) == tag:
			return String(spec["label"])
	return String(tag)


static func ability_tag_for(tag: StringName) -> StringName:
	for spec in EVENT_SPECS:
		if (spec["tag"] as StringName) == tag:
			return spec["ability_tag"] as StringName
	return &"Skill.Trigger"


static func target_scope_name(scope_id: int) -> String:
	var names: Array[String] = ["EVENT_TARGET", "SELF", "ALL_ENEMIES"]
	return names[scope_id] if scope_id >= 0 and scope_id < names.size() else "UNKNOWN"
