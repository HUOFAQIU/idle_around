class_name SoulEvents
extends RefCounted

enum Priority {
	HIGH = 0,
	MEDIUM = 1,
	LOW = 2,
}

const SELF_USED: StringName = &"Event.Combat.SelfUsed"
const BATTLE_STARTED: StringName = &"Event.Battle.Started"
const WEATHER_CHANGED: StringName = &"Event.Weather.Changed"
const WEATHER_TICKED: StringName = &"Event.Weather.Ticked"
const ENEMY_CLICKED: StringName = &"Event.Input.EnemyClicked"
const UNIT_MOVED: StringName = GameplayTags.Event_Movement_UnitMoved
const HEALTH_BELOW_PERCENT: StringName = GameplayTags.Event_Health_BelowPercent
const SOUL_USED: StringName = GameplayTags.Event_Combat_SoulUsed
const FREEZE_APPLIED: StringName = GameplayTags.Event_Combat_FreezeApplied
const SLOW_APPLIED: StringName = GameplayTags.Event_Combat_SlowApplied
const SLUGGISH_APPLIED: StringName = GameplayTags.Event_Combat_SluggishApplied
const DAMAGE_DEALT: StringName = GameplayTags.Event_Combat_DamageDealt
const ENEMY_KILLED: StringName = GameplayTags.Event_Combat_EnemyKilled
const HASTE_APPLIED: StringName = GameplayTags.Event_Combat_HasteApplied
const POISON_APPLIED: StringName = GameplayTags.Event_Combat_PoisonApplied
const BURN_APPLIED: StringName = GameplayTags.Event_Combat_BurnApplied
const SHIELD_GAINED: StringName = GameplayTags.Event_Combat_ShieldGained
const HEAL_APPLIED: StringName = GameplayTags.Event_Combat_HealApplied

const EVENT_SPECS: Array[Dictionary] = [
	{
		"tag": SELF_USED,
		"label": "主动释放",
		"ability_tag": &"Skill.Active",
		"global_listener": false,
	},
	{
		"tag": UNIT_MOVED,
		"label": "敌方移动",
		"ability_tag": GameplayTags.Skill_Trigger_Movement,
		"global_listener": true,
	},
	{
		"tag": HEALTH_BELOW_PERCENT,
		"label": "生命低于比例",
		"ability_tag": GameplayTags.Skill_Trigger_Health,
		"global_listener": false,
	},
	{
		"tag": SOUL_USED,
		"label": "其他魂灵被使用",
		"ability_tag": GameplayTags.Skill_Trigger_SoulUsed,
		"global_listener": false,
	},
	{
		"tag": FREEZE_APPLIED,
		"label": "冻结被施加",
		"ability_tag": GameplayTags.Skill_Trigger_Freeze,
		"global_listener": true,
	},
	{
		"tag": SLOW_APPLIED,
		"label": "减速被施加",
		"ability_tag": GameplayTags.Skill_Trigger_Slow,
		"global_listener": true,
	},
	{
		"tag": SLUGGISH_APPLIED,
		"label": "迟缓被施加",
		"ability_tag": GameplayTags.Skill_Trigger_Sluggish,
		"global_listener": true,
	},
	{
		"tag": DAMAGE_DEALT,
		"label": "造成伤害",
		"ability_tag": GameplayTags.Skill_Trigger_Damage,
		"global_listener": false,
	},
	{
		"tag": ENEMY_KILLED,
		"label": "击杀敌人",
		"ability_tag": GameplayTags.Skill_Trigger_Kill,
		"global_listener": true,
	},
	{
		"tag": HASTE_APPLIED,
		"label": "施加加速",
		"ability_tag": GameplayTags.Skill_Trigger_Haste,
		"global_listener": false,
	},
	{
		"tag": POISON_APPLIED,
		"label": "施加剧毒",
		"ability_tag": GameplayTags.Skill_Trigger_Poison,
		"global_listener": false,
	},
	{
		"tag": BURN_APPLIED,
		"label": "施加灼烧",
		"ability_tag": GameplayTags.Skill_Trigger_Burn,
		"global_listener": false,
	},
	{
		"tag": SHIELD_GAINED,
		"label": "获得护盾",
		"ability_tag": GameplayTags.Skill_Trigger_Shield,
		"global_listener": false,
	},
	{
		"tag": HEAL_APPLIED,
		"label": "获得治疗",
		"ability_tag": GameplayTags.Skill_Trigger_Heal,
		"global_listener": false,
	},
	{
		"tag": BATTLE_STARTED,
		"label": "战斗开始",
		"ability_tag": &"Skill.Trigger.BattleStart",
		"global_listener": true,
	},
	{
		"tag": WEATHER_CHANGED,
		"label": "天气变化",
		"ability_tag": &"Skill.Trigger.WeatherChange",
		"global_listener": true,
	},
	{
		"tag": WEATHER_TICKED,
		"label": "天气脉动",
		"ability_tag": &"Skill.Trigger.WeatherTick",
		"global_listener": true,
	},
	{
		"tag": ENEMY_CLICKED,
		"label": "点击怪物",
		"ability_tag": &"Skill.Trigger.EnemyClicked",
		"global_listener": false,
	},
]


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
