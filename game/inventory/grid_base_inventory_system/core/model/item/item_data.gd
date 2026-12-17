class_name ItemData
extends Resource

signal sig_refresh

## 运行期稳定 ID：由 ModLoader 从 manifest 写入（core 沿用原 ID）。
## 由 ModLoader 写入；不要在资源里手填，也不要拿来显示。
@export_storage var content_id: StringName = &""

@export_group("Common Settings")
## 物品显示名；只用于 UI/日志，不参与 ID、存档查找或唯一性约束
@export var item_name: String = "Item Name"
## 物品大类
@export_enum("ITEM", "SOUL", "VESSEL", "MAP") var category: String = "ITEM"
@export_group("Display Settings")
## 物品图标
@export var icon: Texture2D
## 物品占的列数
@export var columns: int = 1
## 物品占的行数
@export var rows: int = 1
## view 上的材质，如果为空，则尝试获取 ItemView.default_material
@export var material: ShaderMaterial
## 把 shader 需要修改的参数设置在这里
@export var shader_params: Dictionary[String, Variant]


func get_shape() -> Vector2i:
	return Vector2i(columns, rows)


func tooltip_title() -> String:
	return item_name


func make_instance() -> ItemData:
	return duplicate() as ItemData


func activate() -> bool:
	return false


func contains_item(_item: ItemData) -> bool:
	return false


func container_kind_tag() -> String:
	return ""


func set_shader_param(param: String, value: Variant) -> void:
	shader_params = shader_params.duplicate()
	shader_params[param] = value
	sig_refresh.emit()


func can_drop() -> bool:
	return true


func drop() -> void:
	pass


func can_sell() -> bool:
	return true


func can_buy() -> bool:
	return true


func cost() -> void:
	pass


func sold() -> void:
	pass


func collect_problems() -> Array[String]:
	return []
