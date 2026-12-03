@tool
class_name CombatStatModifier
extends Resource

enum Operation {
	ADD = 0,
	PERCENT_ADD = 1,
	MULTIPLY = 2,
}

## 要修改的属性名（如 max_health / damage_bonus / move_speed）
@export var attribute_name: String = ""
## 运算方式：ADD 固定加值 / PERCENT_ADD 百分比加值 / MULTIPLY 乘算倍率
@export var operation: Operation = Operation.ADD
## 修改数值
@export var magnitude: float = 0.0
