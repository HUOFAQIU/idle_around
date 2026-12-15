class_name LootEntry extends Resource

## 掉落物品模板（MapItemData、SoulVesselData 等静态资源）
@export var item: ItemData
## 掉落物品 content_id（用于按 ID 引用 Core 或本包中的物品和魂灵）
@export var item_id: StringName = &""
## 独立掷骰模式下的基础掉落概率（0~1）
@export_range(0.0, 1.0, 0.005) var chance: float = 0.2
## 权重抽选模式下的相对权重
@export_range(0.0, 1000.0, 0.1) var weight: float = 1.0
## 掉落魂灵时的额外情绪稀有度加成（自动夹紧到 1~5）
@export_range(0, 4, 1) var rarity_bonus: int = 0


func resolve_item() -> ItemData:
	if item != null:
		return item
	if item_id.is_empty():
		return null
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var db: Node = tree.root.get_node_or_null(^"ContentDB")
	if db == null or not db.has_method("get_any_item"):
		return null
	return db.call("get_any_item", item_id) as ItemData
