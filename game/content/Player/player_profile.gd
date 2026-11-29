class_name PlayerProfile extends Resource

@export var display_name: String = "小煤灯"
## 初始/最大生命值
@export var max_health: float = 500.0
## 角色 3D 网格（留空时回退默认模型）
@export var mesh_3d: Mesh
## 角色 3D 渲染缩放倍率
@export_range(0.2, 4.0, 0.01) var visual_scale: float = 1.22
