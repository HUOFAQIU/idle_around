class_name LootContext extends RefCounted

var rarity: int = SoulEmotion.DEFAULT_RARITY
var drop_rate_mult: float = 1.0
var extra_rolls: int = 0


static func from_rarity(p_rarity: int) -> LootContext:
	var ctx := LootContext.new()
	ctx.rarity = clampi(p_rarity, 1, 5)
	return ctx


func effective_rarity(bonus: int = 0) -> int:
	return clampi(rarity + bonus, 1, 5)
