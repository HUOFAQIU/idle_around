class_name PlayerProfile extends Resource

@export var display_name: String = "小煤灯"
## 初始/最大生命值
@export var max_health: float = 500.0
## 角色逻辑碰撞半径（与 3D 底座、挤压和贴边射程共用）
@export_range(2.0, 64.0, 0.5) var body_radius: float = 6.0
## 角色 3D 网格（留空时回退默认模型）
@export var mesh_3d: Mesh
## 角色 3D 渲染缩放倍率
@export_range(0.2, 4.0, 0.01) var visual_scale: float = 1.22
## 是否启用手持小煤灯火焰效果
@export var has_coal_lamp_flame: bool = false
## 是否启用手持小煤灯动态点光源、光晕与雾雨散射
@export var has_coal_lamp_light: bool = false
## 手持灯火在角色局部空间中的偏移坐标（米）
@export var coal_lamp_local_offset: Vector3 = Vector3(0.377, 0.624, 0.281)
