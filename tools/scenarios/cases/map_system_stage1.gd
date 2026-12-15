extends ScenarioCase


func case_name() -> StringName:
	return &"map_system_stage1"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	var forest := MapCatalog.get_map(MapCatalog.FOREST_MAP_ID)
	ctx.check(forest != null, "forest_map 应已加载")
	if forest == null:
		return

	var default_item := MapCatalog.make_map_item(MapCatalog.FOREST_MAP_ID)
	var rare_item := MapCatalog.make_map_item(MapCatalog.FOREST_MAP_ID, 4)
	ctx.check(default_item != null and rare_item != null, "应能创建默认与指定稀有度的地图实例")
	if default_item == null or rare_item == null:
		return
	ctx.equal(default_item.effective_rarity(), forest.rarity, "未覆盖 rarity 时应继承模板稀有度")
	ctx.equal(rare_item.effective_rarity(), 4, "实例 rarity 应独立于模板生效")

	_check_rarity_roundtrip(ctx, rare_item, forest)

	var mods := MapRunModifiers.new()
	mods.mob_count_mult = 1.5
	mods.spawn_rate_mult = 2.0
	mods.elite_freq_mult = 2.0
	mods.loot_drop_rate_mult = 1.4
	mods.loot_rarity_bonus = 1
	mods.loot_extra_rolls = 1

	var loot_ctx := LootContext.from_rarity(rare_item.effective_rarity())
	mods.apply_to_loot_context(loot_ctx)
	ctx.equal(loot_ctx.rarity, 5, "MapRunModifiers 应将稀有度 4 + 1 夹紧为 5")
	ctx.check(absf(loot_ctx.drop_rate_mult - 1.4) < 0.001, "MapRunModifiers 应注入掉率倍率")
	ctx.equal(loot_ctx.extra_rolls, 1, "MapRunModifiers 应注入额外 roll 次数")

	_check_modified_run(ctx, mods)


func _check_rarity_roundtrip(
		ctx: ScenarioContext,
		rare_item: MapItemData,
		forest: MapData
) -> void:
	var cloned := rare_item.make_instance() as MapItemData
	ctx.check(cloned != null and cloned != rare_item, "make_instance 应返回独立 MapItemData")
	if cloned != null:
		ctx.equal(cloned.effective_rarity(), 4, "make_instance 应保留实例级 rarity")

	var encoded := SaveCodec.encode_item(rare_item)
	ctx.equal(int(encoded.get("rarity", 0)), 4, "SaveCodec 编码地图实例应保留 rarity")
	var decoded := SaveCodec.decode_item(encoded) as MapItemData
	ctx.check(decoded != null, "SaveCodec 解码带 rarity 的地图应成功")
	if decoded != null:
		ctx.equal(decoded.effective_rarity(), 4, "SaveCodec 往返应还原实例 rarity")

	var legacy_record := {
		"kind": SaveCodec.KIND_MAP,
		"id": String(MapCatalog.FOREST_MAP_ID),
		"name": "旧档森林",
	}
	var legacy_decoded := SaveCodec.decode_item(legacy_record) as MapItemData
	ctx.check(legacy_decoded != null, "无 rarity 字段的旧地图存档应兼容解码")
	if legacy_decoded != null:
		ctx.equal(legacy_decoded.effective_rarity(), forest.rarity, "旧地图存档应回退模板稀有度")


func _check_modified_run(ctx: ScenarioContext, mods: MapRunModifiers) -> void:
	var test_map := MapData.new()
	test_map.content_id = &"test_stage1_map"
	test_map.display_name = "测试地图"
	test_map.mob_total = 4
	test_map.mob_interval_seconds = 1.0
	test_map.elite_every_mob_kills = 4
	var mob_entry := MapSpawnPoolEntry.new()
	mob_entry.monster_id = &"green_slime_monster"
	mob_entry.level_range = Vector2i(1, 1)
	test_map.mob_pool = [mob_entry]
	var elite_entry := MapSpawnPoolEntry.new()
	elite_entry.monster_id = &"purple_slime_monster"
	elite_entry.level_range = Vector2i(3, 3)
	test_map.elite_pool = [elite_entry]
	var boss_entry := MapSpawnPoolEntry.new()
	boss_entry.monster_id = &"slime_king_monster"
	boss_entry.level_range = Vector2i(5, 5)
	test_map.boss_entry = boss_entry

	var run_state := MapRun.new(test_map, mods)
	ctx.equal(run_state.effective_mob_total(), 6, "mob_count_mult=1.5 应将 4 只小怪放大为 6 只")
	ctx.check(absf(run_state.effective_mob_interval() - 0.5) < 0.001, "spawn_rate_mult=2.0 应将刷怪间隔减半为 0.5s")
	ctx.equal(run_state.effective_elite_threshold(), 2, "elite_freq_mult=2.0 应将精英阈值从 4 降为 2")
	ctx.equal(run_state.phase(), MapRun.Phase.MOB_PHASE, "开局应处于 MOB_PHASE")

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130
	run_state.take_initial_spawns(rng)
	run_state.advance(2.5, rng)
	ctx.equal(run_state.progress().x, 6, "2.5s 内应刷满 6 只修饰后小怪")

	var boss_spawned := false
	for i in 6:
		var spawns := run_state.on_monster_killed(&"green_slime_monster", MonsterData.Tier.MOB, rng)
		for req in spawns:
			if bool(req.get("is_boss", false)):
				boss_spawned = true
	ctx.check(boss_spawned, "击杀全部修饰后小怪应刷出 Boss")
	ctx.equal(run_state.phase(), MapRun.Phase.BOSS_PHASE, "Boss 刷出后应进入 BOSS_PHASE")
	ctx.check(not run_state.is_finished(), "Boss 未击杀前地图未完成")

	run_state.on_monster_killed(&"slime_king_monster", MonsterData.Tier.BOSS, rng)
	ctx.equal(run_state.phase(), MapRun.Phase.CLEARED, "击败 Boss 后应进入 CLEARED")
	ctx.check(run_state.is_finished(), "击败 Boss 且小怪清完后 is_finished 应为 true")
