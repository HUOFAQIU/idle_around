class_name PlayerProfile extends Resource

@export var display_name: String = "小修女"
## 初始/最大生命值
@export var max_health: float = 500.0
## 角色逻辑碰撞半径（与 3D 底座、挤压和贴边射程共用）
@export_range(2.0, 64.0, 0.5) var body_radius: float = 6.0
## 角色 3D 网格路径（留空时回退默认模型）
@export_file("*.res", "*.tres", "*.mesh", "*.obj") var mesh_3d_path: String = ""
## 角色 3D 渲染缩放倍率
@export_range(0.2, 4.0, 0.01) var visual_scale: float = 1.22

var _mesh_3d_cache: Mesh
var _mesh_3d_loaded_path: String = ""


func resolve_mesh_3d() -> Mesh:
	if mesh_3d_path.is_empty():
		return null
	if _mesh_3d_cache != null and _mesh_3d_loaded_path == mesh_3d_path:
		return _mesh_3d_cache
	_mesh_3d_loaded_path = mesh_3d_path
	_mesh_3d_cache = ResourceLoader.load(mesh_3d_path) as Mesh
	return _mesh_3d_cache
