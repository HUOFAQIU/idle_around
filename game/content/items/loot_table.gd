class_name LootTable extends Resource

## 掉落池列表（单张表可混装保底权重池与独立惊喜池）
@export var pools: Array[LootPool] = []


func collect_problems(problems: Array[String], label: String) -> void:
	for i in pools.size():
		var pool := pools[i]
		if pool == null:
			problems.append("%s：第 %d 个掉落池为空" % [label, i])
			continue
		pool.collect_problems(problems, "%s[%d]" % [label, i])
