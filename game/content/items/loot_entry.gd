class_name LootEntry extends Resource

## 掉落物品模板（SoulData、MapItemData、SoulVesselData、QuantityStoneData 等）
@export var item: ItemData
## 独立掷骰模式下的基础掉落概率（0~1）
@export_range(0.0, 1.0, 0.005) var chance: float = 0.2
## 权重抽选模式下的相对权重
@export_range(0.0, 1000.0, 0.1) var weight: float = 1.0
## 掉落魂灵时的额外情绪稀有度加成（自动夹紧到 1~5）
@export_range(0, 4, 1) var rarity_bonus: int = 0
