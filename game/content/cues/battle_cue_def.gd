@tool
class_name BattleCueDef
extends Resource

enum Kind {
	RING_PARTICLES = 0,
	CLAW_SLASH = 1,
	GROUND_SLAM = 2,
	LIGHTNING_BOLT = 3,
	TRIDENT_THRUST = 4,
}

const DEFAULT_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const DEFAULT_SPARK_COLOR := Color(2.4, 1.7, 0.6, 1.0)

## 编辑器与下拉框展示名称
@export var display_name: String = ""
## 3D 表现类型
@export var kind: Kind = Kind.RING_PARTICLES
## 主色调（光环 / 闪电 / 状态粒子）
@export var color: Color = DEFAULT_COLOR
## 火花粒子色调
@export var spark_color: Color = DEFAULT_SPARK_COLOR
## 基础半径（米）
@export_range(0.1, 30.0, 0.05) var radius: float = 1.2
## 是否根据魂灵使用范围最高环动态换算半径
@export var use_ring_radius: bool = false
## 特效持续时间（秒）
@export_range(0.05, 5.0, 0.02) var duration: float = 0.36
## 光环上升高度（米）
@export_range(0.0, 5.0, 0.02) var rise: float = 0.2
## 伴随火花数量
@export_range(0, 40, 1) var spark_count: int = 4
## 火花初速度
@export_range(0.0, 20.0, 0.1) var spark_speed: float = 3.2
## 绑定音效名（对应 windows/Battle/assets/audio/<sfx_name>.wav）
@export var sfx_name: String = ""
## 音效音量
@export_range(0.0, 1.0, 0.02) var sfx_volume: float = 0.6
## 震屏强度（0 = 不震屏）
@export_range(0.0, 2.0, 0.02) var shake_amount: float = 0.0
## 震屏上限
@export_range(0.0, 2.0, 0.02) var shake_cap: float = 0.45
## 同帧预算分组名
@export var budget_group: String = "status"
## 同帧最大触发次数
@export_range(1, 64, 1) var budget_max: int = 10
## 火花同帧预算分组名（可选）
@export var spark_budget_group: String = ""
## 火花同帧最大触发次数
@export_range(1, 64, 1) var spark_budget_max: int = 10
