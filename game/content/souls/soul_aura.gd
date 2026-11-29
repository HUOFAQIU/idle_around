class_name SoulAura
extends Resource

enum Op {
	ADD = 0,
	MUL = 1,
	DERIVED = 2,
}

enum DerivedSource {
	SELF_ATTR = 0,
	TARGET_ATTR = 1,
	BOARD_COUNT = 2,
}

enum RoundMode {
	NONE = 0,
	FLOOR = 1,
	ROUND = 2,
	CEIL = 3,
}

## 光环名称；用于调试与编辑器展示
@export var aura_name: String = ""
## 作用目标魂灵过滤器；魂灵光环留空表示仅作用于自己，容器光环留空表示容器内全部魂灵
@export var target_filter: SoulFilter
## 生效所需棋盘前置条件（AND 组合）
@export var prereqs: Array[BoardPrereq] = []
## 要修改的目标属性键（见 SoulAttrKeys）
@export var target_attr: StringName = &""
## 拓扑阶段与运算：ADD（阶段1加值）→ MUL（阶段2倍率增量）→ DERIVED（阶段3派生）
@export var op: Op = Op.ADD
## 固定数值（ADD 加值 / MUL 倍率增量如 0.25=+25% / DERIVED 系数如 0.1）
@export var value: float = 0.0
## 可选：从光环宿主属性读取动态数值；非空时覆盖 value
@export var value_attr: StringName = &""
## DERIVED 阶段的数据来源（宿主属性 / 目标自身属性 / 棋盘匹配魂灵数）
@export var derived_source: DerivedSource = DerivedSource.SELF_ATTR
## DERIVED 阶段读取的源属性键（SELF_ATTR / TARGET_ATTR 时必填）
@export var source_attr: StringName = &""
## DERIVED 阶段为 BOARD_COUNT 时用于计数的魂灵过滤器
@export var count_filter: SoulFilter
## DERIVED 阶段取整策略
@export var round_mode: RoundMode = RoundMode.NONE


func prereqs_met(board: Array, source: Variant = null) -> bool:
	for prereq in prereqs:
		if prereq != null and not prereq.is_satisfied(board, source):
			return false
	return true


func resolve_value(source_attrs: Object) -> float:
	if value_attr != &"" and source_attrs != null and source_attrs.has_method("get_value"):
		return float(source_attrs.call("get_value", value_attr))
	return value


func apply_rounding(raw: float) -> float:
	match round_mode:
		RoundMode.FLOOR:
			return floorf(raw)
		RoundMode.ROUND:
			return roundf(raw)
		RoundMode.CEIL:
			return ceilf(raw)
		_:
			return raw
