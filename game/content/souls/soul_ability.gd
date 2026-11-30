class_name SoulAbility
extends Resource

enum Priority {
	HIGH = 0,
	MEDIUM = 1,
	LOW = 2,
}

const TRIGGER_ON_USE: StringName = &"Event.Combat.SelfUsed"

const EVENT_SPECS: Array[Dictionary] = [
	{
		"tag": TRIGGER_ON_USE,
		"label": "主动释放",
		"ability_tag": &"Skill.Active",
		"global_listener": false,
	},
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
		"label": "冻结被施加",
		"ability_tag": GameplayTags.Skill_Trigger_Freeze,
		"global_listener": true,
	},
	{
		"tag": GameplayTags.Event_Combat_SlowApplied,
		"label": "减速被施加",
		"ability_tag": GameplayTags.Skill_Trigger_Slow,
		"global_listener": true,
	},
	{
		"tag": GameplayTags.Event_Combat_SluggishApplied,
		"label": "迟缓被施加",
		"ability_tag": GameplayTags.Skill_Trigger_Sluggish,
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

## 能力名称；用于日志与编辑器展示
@export var ability_name: String = ""
## 同帧同事件下的执行优先级（HIGH 先于 MEDIUM 先于 LOW）
@export var priority: Priority = Priority.MEDIUM
## 触发事件标签列表（OR 组合）；包含 Event.Combat.SelfUsed 表示主动充能满时释放
@export var triggers: Array[StringName] = []
## 当事件附带来源魂灵时过滤来源魂灵（例：相邻魂灵被使用时）
@export var trigger_filter: SoulFilter
## 棋盘前置条件（AND 组合）
@export var prereqs: Array[BoardPrereq] = []
## 触发后按序执行的动作列表
@export var actions: Array[SoulAction] = []
## 生命低于比例事件阈值（0~1）
@export_range(0.0, 1.0, 0.01) var threshold_ratio: float = 0.5
## 造成伤害事件：仅暴击时触发
@export var require_crit: bool = false
## 造成伤害事件：默认忽略周期 DoT 伤害
@export var ignore_dot: bool = true
## 每场战斗只触发一次
@export var once_per_battle: bool = false
## 触发判定最大距离（连续逻辑距离，贴边判定）；0 = 不限
@export_range(0.0, 2000.0, 1.0) var max_range: float = 0.0


func is_active_use() -> bool:
	return triggers.has(TRIGGER_ON_USE)


func listens_to(event_tag: StringName) -> bool:
	return triggers.has(event_tag)


func prereqs_met(board: Array, source: Variant = null) -> bool:
	for prereq in prereqs:
		if prereq != null and not prereq.is_satisfied(board, source):
			return false
	return true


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
