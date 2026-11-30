extends ScenarioCase


func case_name() -> StringName:
	return &"map_system_stage3"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	MapBoard.clear()
	var cmd_res := CommandRegistry.run("map.unlock_stones")
	ctx.check(bool(cmd_res.get("ok", false)), "终端命令 map.unlock_stones 应执行成功")
	ctx.equal(MapBoard.get_unlocked_stone_ids().size(), 3, "map.unlock_stones 应解锁全部 3 颗修饰石")
	MapBoard.clear()

	var all_stones := MapStoneCatalog.get_all()
	ctx.equal(all_stones.size(), 3, "核心修饰石目录应包含 3 颗修饰石")

	var qty := MapStoneCatalog.get_stone(&"quantity_stone")
	var haste := MapStoneCatalog.get_stone(&"haste_stone")
	ctx.check(qty != null and haste != null, "数量石与疾速石应成功加载")
	if qty == null or haste == null:
		return

	ctx.check(not MapBoard.is_stone_unlocked(&"quantity_stone"), "初始状态下数量石未解锁")
	ctx.check(not MapBoard.set_stone_slot(0, &"quantity_stone"), "未解锁的修饰石不能装入地图板插槽")

	for _i in 99:
		MapBoard.record_enemy_kill(MonsterData.Tier.MOB)
	ctx.check(not MapBoard.is_stone_unlocked(&"quantity_stone"), "击杀 99 只时数量石尚未解锁")
	MapBoard.record_enemy_kill(MonsterData.Tier.MOB)
	ctx.check(MapBoard.is_stone_unlocked(&"quantity_stone"), "累计击杀满 100 只应自动解锁数量石")

	MapBoard.record_enemy_kill(MonsterData.Tier.BOSS)
	ctx.check(MapBoard.is_stone_unlocked(&"haste_stone"), "首次击杀首领应自动解锁疾速石")

	ctx.check(MapBoard.set_stone_slot(0, &"quantity_stone"), "已解锁数量石应能装入 0 号插槽")
	ctx.check(MapBoard.set_stone_slot(1, &"haste_stone"), "已解锁疾速石应能装入 1 号插槽")
	ctx.check(MapBoard.set_stone_slot(2, &"quantity_stone"), "同颗修饰石换槽时应自动从旧槽移出并保持唯一")
	ctx.equal(MapBoard.get_stone_slot(0), &"", "旧槽位应被清空")
	ctx.equal(MapBoard.get_stone_slot(2), &"quantity_stone", "新槽位应持有数量石")

	var mods := MapBoard.build_run_modifiers()
	ctx.check(absf(mods.mob_count_mult - 1.5) < 0.001, "数量石应生效 mob_count_mult=1.5")
	ctx.check(absf(mods.spawn_rate_mult - 1.5) < 0.001, "疾速石应生效 spawn_rate_mult=1.5")
	ctx.check(absf(mods.elite_freq_mult - 1.5) < 0.001, "疾速石应生效 elite_freq_mult=1.5")

	var doc := SaveDocument.empty()
	var participant := MapBoardSaveParticipant.new()
	participant.collect_into(doc)
	MapBoard.clear()
	ctx.check(not MapBoard.is_stone_unlocked(&"quantity_stone"), "clear 后内存应清空")
	participant.apply_from(doc, true)
	ctx.check(MapBoard.is_stone_unlocked(&"quantity_stone") and MapBoard.is_stone_unlocked(&"haste_stone"), "存档恢复后应保留已解锁修饰石")
	ctx.equal(MapBoard.get_stone_slot(2), &"quantity_stone", "存档恢复后应保留插槽装配")

	var frost_ruins := MapCatalog.get_map(&"frost_ruins_map")
	ctx.check(frost_ruins != null, "第二张地图 frost_ruins_map 应已注册加载")
	if frost_ruins != null:
		ctx.check(frost_ruins.collect_problems().is_empty(), "frost_ruins_map 校验应无错误")
		ctx.check(frost_ruins.stage_preset != null and not frost_ruins.stage_preset.grass_enabled, "frost_ruins_map 应挂载关闭草坪的舞台预设")

	var inv_scene := load("res://windows/Inventory/inventory_window.tscn") as PackedScene
	ctx.check(inv_scene != null, "inventory_window.tscn 应加载成功")
	if inv_scene != null:
		var inv := inv_scene.instantiate() as InventoryWindow
		var tree := Engine.get_main_loop() as SceneTree
		tree.root.add_child(inv)
		await tree.process_frame
		inv.show_stones_page()
		ctx.check(inv.is_showing_stones(), "仓库窗口应能切换到修饰石专属页")
		inv.set_page(0)
		ctx.check(not inv.is_showing_stones(), "仓库窗口切回普通页签应关闭修饰石页")
		tree.root.remove_child(inv)
		inv.free()

	MapBoard.clear()
