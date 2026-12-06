class_name LootPool extends Resource

enum Mode {
	INDEPENDENT,
	WEIGHTED_PICK,
}

## 抽选模式：独立掷骰（逐条判概率）或权重抽选（N 选 1）
@export var mode: Mode = Mode.INDEPENDENT
## 权重抽选模式下的抽取次数区间 [min, max]
@export var rolls: Vector2i = Vector2i(1, 1)
## 权重抽选模式下不掉落（空手）的权重，0 表示保底必出
@export_range(0.0, 1000.0, 0.1) var nothing_weight: float = 0.0
## 掉落条目列表
@export var entries: Array[LootEntry] = []


func collect_problems(problems: Array[String], label: String) -> void:
	if rolls.x < 0 or rolls.y < rolls.x:
		problems.append("%s：rolls 非法 %s" % [label, rolls])
	if nothing_weight < 0.0:
		problems.append("%s：nothing_weight 不能为负" % label)
	for entry in entries:
		if entry == null or (entry.item == null and entry.item_id.is_empty()):
			problems.append("%s：存在空掉落条目" % label)
