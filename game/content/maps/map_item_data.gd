extends ItemData
class_name MapItemData

## 这张地图对应的配置
@export var map_data: MapData
## 实例级稀有度（0 表示沿用所属 MapData 的默认稀有度）
@export_range(0, 5) var rarity: int = 0


func map_id() -> StringName:
	return map_data.content_id if map_data != null else &""


func effective_rarity() -> int:
	if rarity >= 1:
		return clampi(rarity, 1, 5)
	if map_data != null:
		return clampi(map_data.rarity, 1, 5)
	return SoulEmotion.DEFAULT_RARITY


func make_instance() -> ItemData:
	var copy := duplicate() as MapItemData
	if copy == null:
		return null
	copy.map_data = map_data
	copy.rarity = rarity
	return copy


func tooltip_title() -> String:
	return map_data.display_name if map_data != null else item_name
