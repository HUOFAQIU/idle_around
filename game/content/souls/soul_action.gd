class_name SoulAction
extends Resource

enum Verb {
	DEAL_DAMAGE,
	APPLY_BURN,
	APPLY_POISON,
	GAIN_SHIELD,
	HEAL,
	APPLY_REGEN,
	FREEZE_UNIT,
	APPLY_SWIFT,
	APPLY_SLUGGISH,
	HASTE_SOUL,
	SLOW_SOUL,
	FREEZE_SOUL,
	CHARGE_SOUL,
	MODIFY_SOUL_ATTR,
	GRANT_UNIT_EFFECT,
}

enum UnitTargetMode {
	EVENT_TARGET,
	SELF,
	RANDOM_ENEMY,
	REPEAT_ENEMY,
	LOWEST_HP_ALLY,
	NEAREST_ENEMY,
	ALL_ENEMIES,
	ALL_ALLIES,
	LOWEST_HP_ENEMY,
}

enum ModifyOp {
	ADD,
	MUL,
}

## 声明式动作动词
@export var verb: Verb = Verb.DEAL_DAMAGE
## 从宿主属性表读取的主数值键；留空则使用 flat_amount
@export var amount_attr: StringName = &""
## 未指定 amount_attr 时的固定数值
@export var flat_amount: float = 0.0
## 对读取数值的乘算缩放系数（例：0.5 表示半伤）
@export var scale: float = 1.0
## 持续时间属性键；留空则使用 flat_duration
@export var duration_attr: StringName = &""
## 未指定 duration_attr 时的固定持续秒数
@export_range(0.0, 60.0, 0.1) var flat_duration: float = 0.0

## 单位类动词的目标选择模式
@export var unit_target_mode: UnitTargetMode = UnitTargetMode.NEAREST_ENEMY
## 单位目标数量（RANDOM_ENEMY / REPEAT_ENEMY / LOWEST_HP_ALLY / LOWEST_HP_ENEMY / NEAREST_ENEMY 用）
@export var unit_count: int = 1
## 友方目标模式时是否包含自己
@export var include_self: bool = false
## 射程（连续逻辑距离，贴边判定）；0 表示读 range_attr 或不限
@export_range(0.0, 2000.0, 1.0) var max_range: float = 0.0
## 可选射程属性键（当 max_range == 0 时读取）
@export var range_attr: StringName = &""

## 魂灵类动词（加速/减速/冻结/充能/改属性）的魂灵过滤器
@export var soul_filter: SoulFilter
## 魂灵目标数量上限；0 表示作用于全部匹配魂灵，>0 表示随机抽取 N 个
@export var soul_count: int = 0

## MODIFY_SOUL_ATTR：要修改的目标属性键
@export var target_attr_key: StringName = &""
## MODIFY_SOUL_ATTR：修改运算（ADD 局内加值 / MUL 局内百分比倍率）
@export var modify_op: ModifyOp = ModifyOp.ADD

## 投射物速度；0 表示瞬发命中
@export_range(0.0, 2000.0, 10.0) var projectile_speed: float = 0.0
## 投射物颜色
@export var projectile_color: Color = Color(1.0, 0.85, 0.4, 1.0)
## 命中视觉 Cue 标签（可选）
@export_custom(PROPERTY_HINT_NONE, "gas::tag") var hit_cue_tag: StringName = &""
## GRANT_UNIT_EFFECT 兜底自定义 GAS 效果（可选）
@export var custom_effect: GameplayEffect


func is_soul_verb() -> bool:
	return (
		verb == Verb.HASTE_SOUL
		or verb == Verb.SLOW_SOUL
		or verb == Verb.FREEZE_SOUL
		or verb == Verb.CHARGE_SOUL
		or verb == Verb.MODIFY_SOUL_ATTR
	)


func resolve_amount(attrs: Object) -> float:
	var raw := flat_amount
	if amount_attr != &"" and attrs != null and attrs.has_method("get_value"):
		raw = float(attrs.call("get_value", amount_attr))
	return raw * scale


func resolve_duration(attrs: Object) -> float:
	if duration_attr != &"" and attrs != null and attrs.has_method("get_value"):
		return maxf(float(attrs.call("get_value", duration_attr)), 0.0)
	return maxf(flat_duration, 0.0)


func resolve_range(attrs: Object) -> float:
	if max_range > 0.0:
		return max_range
	if range_attr != &"" and attrs != null and attrs.has_method("get_value"):
		return maxf(float(attrs.call("get_value", range_attr)), 0.0)
	return 0.0
