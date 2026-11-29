class_name BoardPrereq
extends Resource

enum Compare {
	AT_LEAST,
	AT_MOST,
	EXACTLY,
}

## 用于统计棋盘上符合条件魂灵数量的过滤器；留空表示统计全部魂灵
@export var filter: SoulFilter
## 数量比较方式
@export var compare: Compare = Compare.AT_LEAST
## 目标数量阈值
@export var count: int = 1
## 对最终条件取反
@export var negate: bool = false


func is_satisfied(board: Array, source: Variant = null) -> bool:
	var matched_count := 0
	for entry in board:
		if entry == null:
			continue
		if filter == null or filter.matches(entry, source):
			matched_count += 1
	var passed := false
	match compare:
		Compare.AT_LEAST:
			passed = matched_count >= count
		Compare.AT_MOST:
			passed = matched_count <= count
		Compare.EXACTLY:
			passed = matched_count == count
	return (not passed) if negate else passed
