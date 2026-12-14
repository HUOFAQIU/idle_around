class_name MonsterSoulEntry
extends Resource

## 携带的魂灵 content_id
@export var soul_id: StringName = &""
## 掉落几率（0~1）
@export_range(0.0, 1.0, 0.01) var drop_chance: float = 0.2


func resolve_soul() -> SoulData:
	if soul_id.is_empty():
		return null
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var ml: Node = tree.root.get_node_or_null(^"ModLoader")
	if ml == null or not ml.has_method("get_soul"):
		return null
	return ml.call("get_soul", soul_id) as SoulData
