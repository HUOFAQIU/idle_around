extends ScenarioCase


func case_name() -> StringName:
	return &"loot_pipeline"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	var vessel := load("res://base_mods/core/vessels/mei_you_deng/mei_you_deng_vessel.tres") as ItemData
	var kong_lang := ContentDB.get_soul(&"kong_lang_soul")
	var forest := load("res://base_mods/core/maps/forest/forest_map.tres") as MapData
	ctx.check(vessel != null and kong_lang != null and forest != null, "基础掉落测试资源应加载成功")
	if vessel == null or kong_lang == null or forest == null:
		return

	var problems := forest.collect_problems()
	ctx.check(problems.is_empty(), "forest_map 含阶位掉落表应无校验错误：%s" % str(problems))

	var boss_table := forest.loot_table_for_tier(MonsterData.Tier.BOSS)
	ctx.check(boss_table != null, "forest_map 应配置 Boss 掉落表")

	var delivered: Array[ItemData] = []
	var drop_events: Array[BattleEvent] = []
	var overflow_events: Array[BattleEvent] = []
	var bus := BattleEventBus.new()
	_connect_drop_events(bus, drop_events, overflow_events)
	var deliver := func(item: ItemData) -> bool:
		delivered.append(item)
		return true
	var roller := LootRoller.new(bus, deliver)

	var unit := BattleUnit.new()
	unit.position = Vector2(12.0, -8.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130
	var loot_ctx := LootContext.from_rarity(2)
	for _i in 10:
		var before := delivered.size()
		roller.roll_with_context(unit, rng, loot_ctx, boss_table)
		ctx.check(delivered.size() > before, "Boss 保底权重池（nothing_weight=0）每次必掉至少 1 件")

	var vessel_entry := LootEntry.new()
	vessel_entry.item = vessel
	vessel_entry.chance = 1.0
	var vessel_pool := LootPool.new()
	vessel_pool.mode = LootPool.Mode.INDEPENDENT
	vessel_pool.entries = [vessel_entry]
	var vessel_table := LootTable.new()
	vessel_table.pools = [vessel_pool]
	var before_v := delivered.size()
	roller.roll_with_context(unit, rng, loot_ctx, vessel_table)
	roller.roll_with_context(unit, rng, loot_ctx, vessel_table)
	_check_vessel_clones(ctx, delivered, before_v, vessel)

	var kl_entry := LootEntry.new()
	kl_entry.item = kong_lang
	kl_entry.chance = 1.0
	kl_entry.rarity_bonus = 1
	var kl_pool := LootPool.new()
	kl_pool.mode = LootPool.Mode.INDEPENDENT
	kl_pool.entries = [kl_entry]
	var kl_table := LootTable.new()
	kl_table.pools = [kl_pool]
	var before_kl := delivered.size()
	roller.roll_with_context(unit, rng, loot_ctx, kl_table)
	_check_soul_drop(ctx, delivered, before_kl, kong_lang, drop_events)

	_check_mob_pool(ctx, forest)

	var full_roller := LootRoller.new(bus, func(_item: ItemData) -> bool: return false)
	full_roller.roll_with_context(unit, rng, loot_ctx, boss_table)
	ctx.check(not overflow_events.is_empty(), "仓库满时应发出 drop_overflow 事件")
	unit.free()


func _connect_drop_events(
		bus: BattleEventBus,
		drop_events: Array[BattleEvent],
		overflow_events: Array[BattleEvent]
) -> void:
	bus.emitted.connect(func(ev: BattleEvent) -> void:
		if ev.type == "drop":
			drop_events.append(ev)
		elif ev.type == "drop_overflow":
			overflow_events.append(ev)
	)


func _check_vessel_clones(
		ctx: ScenarioContext,
		delivered: Array[ItemData],
		before_v: int,
		vessel: ItemData
) -> void:
	ctx.check(delivered.size() == before_v + 2, "非魂灵 100% 掉落池两次应产出 2 件")
	if delivered.size() >= before_v + 2:
		var v1 := delivered[before_v]
		var v2 := delivered[before_v + 1]
		ctx.check(v1 != vessel and v1 != v2, "非魂灵物品应独立克隆实例，不共享模板")


func _check_soul_drop(
		ctx: ScenarioContext,
		delivered: Array[ItemData],
		before_kl: int,
		kong_lang: SoulData,
		drop_events: Array[BattleEvent]
) -> void:
	ctx.check(delivered.size() == before_kl + 1, "独立 100% 掉落池应精准产出 1 件魂灵")
	if delivered.size() > before_kl:
		var rolled := delivered[before_kl] as SoulData
		ctx.check(rolled != null and rolled != kong_lang and not rolled.emotions.is_empty(), "带情绪区间的魂灵掉落应实例化并 roll 出情绪")
		ctx.equal(int(drop_events[-1].fields.get("rarity", 0)), 3, "rarity_bonus=1 应将基础稀有度 2 提升为 3")

	ctx.check(not drop_events.is_empty(), "掉落应发出 BattleEvent(drop)")
	if not drop_events.is_empty():
		var ev := drop_events[0]
		ctx.check(ev.fields.has("category") and ev.fields.has("world_pos") and ev.fields.has("rarity"), "drop 事件应携带 category/rarity/world_pos")


func _check_mob_pool(ctx: ScenarioContext, forest: MapData) -> void:
	var mob_table := forest.loot_table_for_tier(MonsterData.Tier.MOB)
	ctx.check(mob_table != null and not mob_table.pools.is_empty(), "forest_map 应配置小怪掉落表")
	if mob_table != null and not mob_table.pools.is_empty():
		var mob_pool := mob_table.pools[0]
		for entry in mob_pool.entries:
			ctx.check(entry != null and entry.resolve_item() != null, "小怪掉落表 item_id 应解析到魂灵模板")
