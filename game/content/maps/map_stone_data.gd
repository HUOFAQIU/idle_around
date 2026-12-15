class_name MapStoneData
extends Resource

## 运行期唯一标识
@export var content_id: StringName = &""
## 显示名称
@export var display_name: String = ""
## 图标
@export var icon: Texture2D
## 简短描述
@export var description: String = ""
## 未解锁时的成就条件说明
@export var unlock_hint: String = ""
## 成就类型：total_kills / boss_kills
@export_enum("total_kills", "boss_kills") var unlock_metric: String = "total_kills"
## 达成解锁所需的目标计数
@export var unlock_target: int = 100

@export_group("Modifiers")
@export_range(0.5, 5.0, 0.05) var mob_count_mult: float = 1.0
@export_range(0.5, 5.0, 0.05) var spawn_rate_mult: float = 1.0
@export_range(0.5, 5.0, 0.05) var elite_freq_mult: float = 1.0
@export_range(0.5, 5.0, 0.05) var enemy_hp_mult: float = 1.0
@export_range(0.5, 5.0, 0.05) var enemy_speed_mult: float = 1.0
@export_range(0.5, 5.0, 0.05) var loot_drop_rate_mult: float = 1.0
@export_range(0, 4, 1) var loot_rarity_bonus: int = 0
@export_range(0, 4, 1) var loot_extra_rolls: int = 0
## 覆写本局基础天气的 ID（留空表示不覆写地图天气）
@export var override_weather_id: StringName = &""


func apply_to_modifiers(mods: MapRunModifiers) -> void:
	if mods == null:
		return
	mods.mob_count_mult *= maxf(mob_count_mult, 0.05)
	mods.spawn_rate_mult *= maxf(spawn_rate_mult, 0.05)
	mods.elite_freq_mult *= maxf(elite_freq_mult, 0.05)
	mods.enemy_hp_mult *= maxf(enemy_hp_mult, 0.05)
	mods.enemy_speed_mult *= maxf(enemy_speed_mult, 0.05)
	mods.loot_drop_rate_mult *= maxf(loot_drop_rate_mult, 0.0)
	mods.loot_rarity_bonus += loot_rarity_bonus
	mods.loot_extra_rolls += loot_extra_rolls
	if override_weather_id != &"":
		mods.override_weather_id = override_weather_id


func summary_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	if not is_equal_approx(mob_count_mult, 1.0):
		lines.append("小怪数量 %+d%%" % roundi((mob_count_mult - 1.0) * 100.0))
	if not is_equal_approx(spawn_rate_mult, 1.0):
		lines.append("刷怪速度 %+d%%" % roundi((spawn_rate_mult - 1.0) * 100.0))
	if not is_equal_approx(elite_freq_mult, 1.0):
		lines.append("精英频率 %+d%%" % roundi((elite_freq_mult - 1.0) * 100.0))
	if not is_equal_approx(enemy_hp_mult, 1.0):
		lines.append("怪物生命 %+d%%" % roundi((enemy_hp_mult - 1.0) * 100.0))
	if not is_equal_approx(enemy_speed_mult, 1.0):
		lines.append("怪物移速 %+d%%" % roundi((enemy_speed_mult - 1.0) * 100.0))
	_append_loot_summary(lines)
	if override_weather_id != &"":
		var weather := ModLoader.get_weather(override_weather_id)
		var wname := weather.display_name if weather != null else String(override_weather_id)
		lines.append("基础天气：%s" % wname)
	return lines


func _append_loot_summary(lines: PackedStringArray) -> void:
	if not is_equal_approx(loot_drop_rate_mult, 1.0):
		lines.append("物品掉率 %+d%%" % roundi((loot_drop_rate_mult - 1.0) * 100.0))
	if loot_rarity_bonus > 0:
		lines.append("掉落稀有度 +%d" % loot_rarity_bonus)
	if loot_extra_rolls > 0:
		lines.append("额外掉落掷骰 +%d" % loot_extra_rolls)


func collect_problems() -> Array[String]:
	var problems: Array[String] = []
	if display_name.strip_edges().is_empty():
		problems.append("%s：修饰石缺少 display_name" % content_id)
	if unlock_target <= 0:
		problems.append("%s：修饰石 unlock_target 必须大于 0" % content_id)
	if unlock_metric != "total_kills" and unlock_metric != "boss_kills":
		problems.append("%s：修饰石 unlock_metric 无效：%s" % [content_id, unlock_metric])
	if override_weather_id != &"" and ModLoader.get_weather(override_weather_id) == null:
		problems.append("%s：修饰石覆写天气不存在 %s" % [content_id, override_weather_id])
	return problems
