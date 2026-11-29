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
