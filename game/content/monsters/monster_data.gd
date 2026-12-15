class_name MonsterData extends Resource

enum UnitKind {
	ENEMY,
	FRIEND,
	BOTH,
}

enum Tier {
	MOB,
	ELITE,
	BOSS,
}

enum MovementStyle {
	CHASE,
	ORBIT,
	HOLD_RANGE,
}

enum AttackAI {
	NEAREST,
	LOWEST_HP,
	HIGHEST_TIER,
	GUARD_PLAYER,
	SUPPORT_PLAYER,
}

## 运行期稳定 ID：由 ModLoader 从 manifest 写入（core 沿用原 ID）。
## 由 ModLoader 写入；不要在资源里手填。
@export_storage var content_id: StringName = &""

## 图鉴显示名，也是战斗中的头顶名字
@export var display_name: String = ""
## 图鉴图标，也用作战斗贴图（推荐 AtlasTexture）
@export var icon: Texture2D

## 单位阵营类型：敌方 / 伙伴（Friend）/ 通用
@export var unit_kind: UnitKind = UnitKind.ENEMY
## 怪物阶位：小怪 / 精英 / 首领
@export var tier: Tier = Tier.MOB
## 每级最大生命值（实际血量 = health_per_level * 等级）
@export var health_per_level: float = 100.0
## 移动速度（像素/秒）
@export_range(0.0, 1000.0, 0.1) var move_speed: float = 11.0
## 逻辑碰撞半径（像素，用于单位占位与防穿模）
@export_range(2.0, 128.0, 0.5) var body_radius: float = 8.0
## 移动策略：直追 / 绕圈游走 / 保持交战环
@export var movement_style: MovementStyle = MovementStyle.CHASE
## 交战停步环（0 = 按携带魂灵自动推导或默认近一；1~9 对应 近一~远三）
@export_range(0, 9, 1) var engage_ring: int = 0
## 攻击与选敌 AI：最近目标 / 优先残血 / 优先高阶 / 护卫主角 / 辅助主角
@export var attack_ai: AttackAI = AttackAI.NEAREST
## 携带的魂灵与各自的掉落几率；战斗时按列表顺序生成虚拟魂灵栏
@export var soul_entries: Array[MonsterSoulEntry] = []
## 除魂灵栏之外的专属掉落表（如 Boss 专属掉落或材料）
@export var extra_loot: LootTable
@export_group("3D 表现")
## 3D 战斗网格模型路径（支持官方与第三方 Mod 自包含）
@export_file("*.res", "*.tres", "*.mesh", "*.obj") var mesh_3d_path: String = ""
## 3D 战斗缩放倍率
@export_range(0.2, 4.0, 0.05) var visual_scale: float = 1.0
## 3D 受击特效与头顶血条高度（米）
@export_range(0.1, 4.0, 0.05) var hit_height: float = 0.6
## 3D 击杀碎块颜色
@export var debris_color: Color = Color(0.55, 0.52, 0.48, 1.0)
## 3D GPU 动画配置（留空则使用默认参数）
@export var anim_config: UnitAnimConfig
## 移动脚步/落地音效名（留空时按 hop_move_sync 自动选择 slime_hop / step_soft）
@export var move_sfx_name: String = ""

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


func soul_list() -> Array[SoulData]:
	var result : Array[SoulData] = []
	for entry in soul_entries:
		if entry != null:
			var s := entry.resolve_soul()
			if s != null:
				result.append(s)
	return result


func effective_engage_ring() -> int:
	if engage_ring > 0:
		return clampi(engage_ring, 1, NineRings.RING_COUNT)
	var best_ring: int = 0
	for entry in soul_entries:
		if entry != null:
			var s := entry.resolve_soul()
			if s != null:
				best_ring = maxi(best_ring, NineRings.mask_highest_ring(s.use_ring_mask()))
	return best_ring if best_ring > 0 else 1


func drop_entries() -> Array[DropEntry]:
	var result : Array[DropEntry] = []
	for entry in soul_entries:
		if entry == null:
			continue
		var s := entry.resolve_soul()
		if s == null:
			continue
		var drop := DropEntry.new()
		drop.item = s
		drop.chance = entry.drop_chance
		result.append(drop)
	return result


func max_health_for_level(level: int) -> float:
	return health_per_level * float(maxi(level, 1))


func collect_problems() -> Array[String]:
	var problems: Array[String] = []
	if display_name.is_empty():
		problems.append("怪物 %s 缺少 display_name" % content_id)
	if health_per_level <= 0.0:
		problems.append("怪物 %s 的 health_per_level 必须大于 0：%s" % [content_id, health_per_level])
	if move_speed < 0.0:
		problems.append("怪物 %s 的 move_speed 不能为负：%s" % [content_id, move_speed])
	if not mesh_3d_path.is_empty() and not ResourceLoader.exists(mesh_3d_path):
		problems.append("怪物 %s 的 mesh_3d_path 不存在：%s" % [content_id, mesh_3d_path])
	_check_soul_entries(problems)
	var eff_ring := effective_engage_ring()
	if tier == Tier.BOSS and eff_ring > 3:
		problems.append("首领 %s 的有效交战环不应超过近三（当前 %s）" % [content_id, NineRings.ring_name(eff_ring)])
	return problems


func _check_soul_entries(problems: Array[String]) -> void:
	for entry in soul_entries:
		if entry == null:
			problems.append("怪物 %s 存在空 soul_entry" % content_id)
		elif entry.soul_id.is_empty():
			problems.append("怪物 %s 的 soul_entry 缺少 soul_id" % content_id)
