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
## 移动策略：直追 / 绕圈游走 / 保持射程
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
## 3D 战斗网格模型（支持官方与第三方 Mod 自包含）
@export var mesh_3d: Mesh
## 3D 战斗缩放倍率
@export_range(0.2, 4.0, 0.05) var visual_scale: float = 1.0
## 3D 受击特效与头顶血条高度（米）
@export_range(0.1, 4.0, 0.05) var hit_height: float = 0.6
## 3D 击杀碎块颜色
@export var debris_color: Color = Color(0.55, 0.52, 0.48, 1.0)
## 3D GPU 动画配置（留空则使用默认参数）
@export var anim_config: UnitAnimConfig


func soul_list() -> Array[SoulData]:
	var result : Array[SoulData] = []
	for entry in soul_entries:
		if entry != null and entry.soul != null:
			result.append(entry.soul)
	return result


func effective_engage_ring() -> int:
	if engage_ring > 0:
		return clampi(engage_ring, 1, NineRings.RING_COUNT)
	var best_ring := 0
	for entry in soul_entries:
		if entry != null and entry.soul != null:
			best_ring = maxi(best_ring, NineRings.mask_highest_ring(entry.soul.use_ring_mask()))
	return best_ring if best_ring > 0 else 1


func max_soul_range() -> float:
	var best := 0.0
	for entry in soul_entries:
		if entry != null and entry.soul != null:
			best = maxf(best, entry.soul.max_range())
	return best


func drop_entries() -> Array[DropEntry]:
	var result : Array[DropEntry] = []
	for entry in soul_entries:
		if entry == null or entry.soul == null:
			continue
		var drop := DropEntry.new()
		drop.item = entry.soul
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
	if tier == Tier.BOSS and engage_ring > 3:
		problems.append("首领 %s 的交战环不应超过近三（当前 %s）" % [content_id, NineRings.ring_name(engage_ring)])
	return problems
