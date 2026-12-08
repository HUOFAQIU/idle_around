class_name MapStagePreset
extends Resource

const DEFAULT_COVER_COLOR := Color(0.24, 0.42, 0.16, 1.0)
const DEFAULT_COVER := Vector4(0.42, 0.66, 0.88, 0.60)

## 3D 舞台场景路径（留空时沿用默认森林草坪舞台）
@export_file("*.tscn", "*.scn") var stage_scene_path: String = ""
## 舞台默认天气 ID（留空回退到晴朗 clear_weather；单张地图未覆写 weather_id 时生效）
@export var default_weather_id: StringName = &""

@export_group("Grass")
## 是否启用草坪 MultiMesh
@export var grass_enabled: bool = true
## 草丛网格间距（米）
@export_range(0.08, 0.35, 0.005) var grass_spacing: float = 0.135
## 单簇草片基础宽高（米）
@export var grass_blade_size: Vector2 = Vector2(0.48, 0.36)
## 中心泥土空地半径（米）
@export_range(0.5, 5.0, 0.1) var dirt_clearing_radius: float = 2.0

@export_group("World Cover")
## 世界材质顶面覆层参数（height_min, height_max, normal_min, blend）
@export var world_cover: Vector4 = DEFAULT_COVER
## 世界材质顶面覆层颜色（如苔藓绿、积雪白、沙尘黄）
@export var world_cover_color: Color = DEFAULT_COVER_COLOR


func resolve_stage_scene() -> PackedScene:
	if stage_scene_path.is_empty():
		return null
	return ResourceLoader.load(stage_scene_path) as PackedScene


func collect_problems(problems: Array[String], label: String) -> void:
	if grass_enabled and grass_spacing <= 0.0:
		problems.append("%s：grass_spacing 必须大于 0" % label)
	if not stage_scene_path.is_empty() and not ResourceLoader.exists(stage_scene_path):
		problems.append("%s：stage_scene_path 不存在：%s" % [label, stage_scene_path])
