class_name MapRunModifiers
extends RefCounted

const MIN_SPAWN_INTERVAL: float = 0.05

var mob_count_mult: float = 1.0
var spawn_rate_mult: float = 1.0
var elite_freq_mult: float = 1.0
var enemy_hp_mult: float = 1.0
var enemy_speed_mult: float = 1.0
var loot_drop_rate_mult: float = 1.0
var loot_rarity_bonus: int = 0
var loot_extra_rolls: int = 0
var override_weather_id: StringName = &""


func effective_mob_total(base_total: int) -> int:
	if base_total <= 0:
		return 0
	return maxi(1, ceili(float(base_total) * maxf(mob_count_mult, 0.01)))


func effective_mob_interval(base_interval: float) -> float:
	if base_interval <= 0.0:
		return 0.0
	return maxf(MIN_SPAWN_INTERVAL, base_interval / maxf(spawn_rate_mult, 0.05))


func effective_elite_threshold(base_kills: int) -> int:
	if base_kills <= 0:
		return 0
	return maxi(1, roundi(float(base_kills) / maxf(elite_freq_mult, 0.05)))


func apply_to_loot_context(ctx: LootContext) -> void:
	if ctx == null:
		return
	ctx.rarity = clampi(ctx.rarity + loot_rarity_bonus, 1, 5)
	ctx.drop_rate_mult = maxf(0.0, ctx.drop_rate_mult * maxf(loot_drop_rate_mult, 0.0))
	ctx.extra_rolls = maxi(0, ctx.extra_rolls + loot_extra_rolls)
