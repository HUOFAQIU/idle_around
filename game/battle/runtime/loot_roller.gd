class_name LootRoller extends RefCounted

var _events: BattleEventBus
var _deliver: Callable
var _filter: Callable = Callable()


func _init(events: BattleEventBus, deliver: Callable, loot_filter: Callable = Callable()) -> void:
	_events = events
	_deliver = deliver
	_filter = loot_filter


func roll(
		unit: BattleUnit,
		rng: RandomNumberGenerator,
		rarity: int = SoulEmotion.DEFAULT_RARITY
) -> void:
	roll_with_context(unit, rng, LootContext.from_rarity(rarity), null)


func roll_with_context(
		unit: BattleUnit,
		rng: RandomNumberGenerator,
		ctx: LootContext,
		shared_table: LootTable = null
) -> void:
	if unit == null or rng == null:
		return
	var eff_ctx := ctx if ctx != null else LootContext.new()
	_roll_legacy_drops(unit, rng, eff_ctx)
	if unit.monster_data != null and unit.monster_data.extra_loot != null:
		_roll_table(unit, unit.monster_data.extra_loot, rng, eff_ctx)
	if shared_table != null:
		_roll_table(unit, shared_table, rng, eff_ctx)


func _roll_legacy_drops(unit: BattleUnit, rng: RandomNumberGenerator, ctx: LootContext) -> void:
	for entry in unit.drops:
		if entry == null or entry.item == null:
			continue
		var adj_chance := clampf(entry.chance * ctx.drop_rate_mult, 0.0, 1.0)
		if rng.randf() > adj_chance:
			_emit_roll_miss(unit, entry.item, adj_chance)
			continue
		_deliver_item(unit, entry.item, adj_chance, ctx.effective_rarity(0), rng)


func _roll_table(
		unit: BattleUnit,
		table: LootTable,
		rng: RandomNumberGenerator,
		ctx: LootContext
) -> void:
	for pool in table.pools:
		if pool == null or pool.entries.is_empty():
			continue
		if pool.mode == LootPool.Mode.WEIGHTED_PICK:
			_roll_pool_weighted(unit, pool, rng, ctx)
		else:
			_roll_pool_independent(unit, pool, rng, ctx)


func _roll_pool_independent(
		unit: BattleUnit,
		pool: LootPool,
		rng: RandomNumberGenerator,
		ctx: LootContext
) -> void:
	for entry in pool.entries:
		if entry == null:
			continue
		var template := entry.resolve_item()
		if template == null:
			continue
		var adj_chance := clampf(entry.chance * ctx.drop_rate_mult, 0.0, 1.0)
		if rng.randf() > adj_chance:
			_emit_roll_miss(unit, template, adj_chance)
			continue
		_deliver_item(unit, template, adj_chance, ctx.effective_rarity(entry.rarity_bonus), rng)


func _roll_pool_weighted(
		unit: BattleUnit,
		pool: LootPool,
		rng: RandomNumberGenerator,
		ctx: LootContext
) -> void:
	var valid: Array[LootEntry] = []
	var entry_weight_sum: float = 0.0
	for entry in pool.entries:
		if entry != null and entry.resolve_item() != null and entry.weight > 0.0:
			valid.append(entry)
			entry_weight_sum += entry.weight
	if valid.is_empty():
		return
	var nothing_w := pool.nothing_weight / maxf(ctx.drop_rate_mult, 0.01)
	var total_w := entry_weight_sum + nothing_w
	if total_w <= 0.0:
		return
	var roll_min := maxi(pool.rolls.x, 0)
	var roll_max := maxi(pool.rolls.y, roll_min)
	var total_rolls := rng.randi_range(roll_min, roll_max) + maxi(ctx.extra_rolls, 0)
	for _i in total_rolls:
		var picked := _pick_weighted_entry(valid, total_w, rng)
		if picked == null:
			continue
		var template := picked.resolve_item()
		if template == null:
			continue
		var eff_chance := picked.weight / total_w
		_deliver_item(unit, template, eff_chance, ctx.effective_rarity(picked.rarity_bonus), rng)


func _pick_weighted_entry(
		valid: Array[LootEntry],
		total_w: float,
		rng: RandomNumberGenerator
) -> LootEntry:
	var cursor := rng.randf() * total_w
	var acc: float = 0.0
	for entry in valid:
		acc += entry.weight
		if cursor <= acc:
			return entry
	return null


func _instantiate_item(template: ItemData, rarity: int, rng: RandomNumberGenerator) -> ItemData:
	if template is SoulData:
		var soul := (template as SoulData).make_instance() as SoulData
		SoulEmotionRoller.roll(soul, rarity, rng)
		return soul
	return template.duplicate(true) as ItemData


func _deliver_item(
		unit: BattleUnit,
		template: ItemData,
		chance: float,
		rarity: int,
		rng: RandomNumberGenerator
) -> void:
	var item := _instantiate_item(template, rarity, rng)
	if item == null:
		return
	if _filter.is_valid() and not bool(_filter.call(item)):
		_events.emit_event(BattleEvent.CATEGORY_BATTLE, "drop_filtered", {
			"actor_unit": unit,
			"item": item.item_name,
			"category": item.category,
			"rarity": rarity,
		}, BattleEvent.IMPORTANCE_DETAIL)
		return
	var added: bool = _deliver.call(item) if _deliver.is_valid() else false
	var tier := int(unit.monster_data.tier) if unit.monster_data != null else 0
	var payload := {
		"actor_unit": unit,
		"item": item.item_name,
		"category": item.category,
		"rarity": rarity,
		"tier": tier,
		"world_pos": [unit.position.x, unit.position.y],
		"chance": chance,
		"success": added,
	}
	_events.emit_event(BattleEvent.CATEGORY_BATTLE, "drop", payload, BattleEvent.IMPORTANCE_IMPORTANT)
	if not added:
		_events.emit_event(BattleEvent.CATEGORY_BATTLE, "drop_overflow", payload, BattleEvent.IMPORTANCE_IMPORTANT)


func _emit_roll_miss(unit: BattleUnit, template: ItemData, chance: float) -> void:
	_events.emit_event(BattleEvent.CATEGORY_BATTLE, "drop_roll", {
		"actor_unit": unit,
		"item": template.item_name,
		"chance": chance,
		"success": false,
	}, BattleEvent.IMPORTANCE_DETAIL)
