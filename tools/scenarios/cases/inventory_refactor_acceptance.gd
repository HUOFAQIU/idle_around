extends ScenarioCase

const Common := preload("res://scripts/test_api/common.gd")
const InventoryActions := preload("res://scripts/commands/actions/inventory_actions.gd")
const MemoryStorage := preload("res://scripts/save/testing/memory_save_storage.gd")

const ZERO := Vector2i.ZERO
const RIGHT := Vector2i(2, 0)
const FAR := Vector2i(4, 0)


func case_name() -> StringName:
	return &"inventory_refactor_acceptance"


func needs_main_scene() -> bool:
	return true


func run(ctx: ScenarioContext) -> void:
	var grid := Equipment.vessel_grid()
	var bag := Warehouse.get_page_container(Warehouse.PAGE_COUNT - 1)
	if grid == null or bag == null or not grid.items.is_empty() or not bag.items.is_empty():
		ctx.check(false, "阶段 6A 验收需要空的角色栏和仓库末页")
		return
	var host := Common.find_node_in_scene(GameUI) as GameUI
	if host == null:
		ctx.check(false, "找不到主场景的 GameUI")
		return
	await _check_trade_reservation(ctx, host, grid, bag)
	await _check_section4_e2e(ctx, host, grid, bag)


func _check_trade_reservation(
		ctx: ScenarioContext, host: GameUI, grid: ContainerData, bag: ContainerData
) -> void:
	_check_buy_targets(ctx, grid)
	_check_deliver_and_disposal(ctx, bag)
	await _check_shop_and_commands(ctx, host, grid, bag)


func _check_buy_targets(ctx: ScenarioContext, grid: ContainerData) -> void:
	var fillers := _fill_all_warehouse_pages()
	var lamp := AutoPauseChecks.make_lamp()
	ctx.check(grid.can_fit(lamp), "仓库满时角色栏仍为空")
	ctx.check(not Inventory.shop_service.can_deliver(lamp), "默认购买预检不投向角色栏")
	ctx.check(not Inventory.shop_service.buy(lamp), "仓库满时购买失败")
	ctx.check(grid.items.is_empty(), "购买失败不得把商品放进角色栏")
	_clear_warehouse_fillers(fillers)

	var target := ContainerData.new("trade_target", 1, 1)
	target.max_items = 1
	var existing := ProbeStack.new()
	existing.stack_size = 5
	existing.current_amount = 3
	target.add_item(existing)
	var incoming := ProbeStack.new()
	incoming.stack_size = 5
	incoming.current_amount = 4
	ctx.check(not Inventory.shop_service.can_deliver(incoming, [target]), "余量无空格时预检拒绝")
	ctx.check(not Inventory.shop_service.buy(incoming, [target]), "堆叠余量不足时购买失败")
	ctx.equal(existing.current_amount, 3, "购买失败不得部分修改已有堆叠")
	ctx.equal(incoming.cost_count, 0, "购买失败不触发扣费回调")
	incoming.current_amount = 2
	ctx.check(Inventory.shop_service.can_deliver(incoming, [target]), "可完全合并时预检通过")
	ctx.check(Inventory.shop_service.buy(incoming, [target]), "可完全合并时购买成功")
	ctx.equal(existing.current_amount, 5, "购买成功合并堆叠")
	ctx.equal(incoming.cost_count, 1, "购买成功只触发一次扣费回调")
	incoming.allow_buy = false
	var spare := ContainerData.new("trade_spare", 2, 2)
	ctx.check(not Inventory.shop_service.buy(incoming, [spare]), "can_buy 为假时拒绝购买")
	ctx.equal(incoming.cost_count, 1, "拒绝购买不触发扣费")


func _check_deliver_and_disposal(ctx: ScenarioContext, bag: ContainerData) -> void:
	var events: Array[String] = []
	var on_removed := func(_name: String, _item: ItemData) -> void: events.append("removed")
	var on_disposed := func(_item: ItemData) -> void: events.append("disposed")
	Inventory.sig_inv_item_removed.connect(on_removed)
	Inventory.sig_item_disposed.connect(on_disposed)

	var source := ContainerData.new("trade_src", 3, 2)
	var lamp := AutoPauseChecks.make_lamp()
	source.try_add_to_grid(lamp, Vector2i(1, 0))
	var small := ContainerData.new("trade_small", 1, 1)
	var soul_only := ContainerData.new("trade_soul", 4, 4, ["SOUL"])
	var tool_only := ContainerData.new("trade_tool", 4, 4, ["VESSEL"])
	tool_only.vessel_kind = "TOOL"
	ctx.check(
			not Inventory.shop_service.deliver_from(source, lamp, [small, soul_only, tool_only]),
			"目标满或类型不符时交付失败"
	)
	ctx.equal(source.find_item_data_by_grid(Vector2i(1, 0)), lamp, "交付失败保留来源实例与位置")
	ctx.equal(events, [], "交付失败不发出移除或销毁信号")

	var flaky := ContainerData.new("trade_flaky", 4, 4)
	var gate := {"calls": 0}
	flaky.accept_rule = func(_c: ContainerData, _i: ItemData) -> bool:
		gate["calls"] = int(gate["calls"]) + 1
		return int(gate["calls"]) == 1
	ctx.check(not Inventory.shop_service.deliver_from(source, lamp, [flaky]), "写入期拒绝时回滚")
	ctx.equal(source.find_item_data_by_grid(Vector2i(1, 0)), lamp, "写入失败恢复原锚点")
	ctx.check(flaky.items.is_empty(), "失败目标无残留")
	ctx.check(not events.has("disposed"), "写入失败恢复不发出销毁信号")
	events.clear()

	ctx.check(Inventory.shop_service.deliver_from(source, lamp, [bag]), "交付至仓库成功")
	ctx.check(bag.has_item(lamp) and not source.has_item(lamp), "交付保留原实例并离开来源")
	ctx.equal(events, ["removed"], "正常交付只发移除，不误发销毁")

	events.clear()
	var token := ProbeStack.new()
	bag.try_add_to_grid(token, RIGHT)
	token.allow_sell = false
	ctx.check(Inventory.drag_controller.pick_from_container(bag, RIGHT, ZERO, 48), "拿起待售测试物")
	ctx.check(not Inventory.drag_controller.sell_dragged(), "禁止出售时保留手持")
	ctx.check(Inventory.drag_controller.moving_item == token, "售出失败不丢物")
	token.allow_sell = true
	ctx.check(Inventory.drag_controller.sell_dragged(), "允许出售时卖出手持物")
	ctx.equal(token.sold_count, 1, "卖出触发一次 sold 回调")
	ctx.equal(events, ["removed", "disposed"], "拿起移除后出售销毁发出 disposed")

	Inventory.sig_inv_item_removed.disconnect(on_removed)
	Inventory.sig_item_disposed.disconnect(on_disposed)
	bag.clear()


func _check_shop_and_commands(
		ctx: ScenarioContext, host: GameUI, grid: ContainerData, bag: ContainerData
) -> void:
	var shop_win := Common.ensure_panel(&"shop") as BaseWindow
	Common.show_window(shop_win)
	await host.get_tree().process_frame
	var shop_view := shop_win.find_child("ShopView", true, false) as ShopView
	ctx.check(shop_view != null, "商店窗口包含 ShopView")
	if shop_view != null:
		var good := ProbeStack.new()
		good.item_name = "trade_good"
		var goods: Array[ItemData] = [good]
		var shop_data := ContainerRepository.instance.get_container(shop_view.container_name)
		shop_data.clear()
		Inventory.shop_service.load_goods(shop_data, goods)
		ctx.equal(shop_data.items.size(), 1, "商店加载预览商品")
		shop_view.handle_grid_click(ZERO, ZERO, shop_view.base_size)
		ctx.check(
				Warehouse.get_page_container(0).items.size() == 1,
				"点击商店商品通过预检交付到仓库"
		)
		var locked := ProbeStack.new()
		locked.allow_sell = false
		bag.add_item(locked)
		Inventory.opened_containers.append(bag.container_name)
		ctx.check(not Inventory.quick_sell_from(bag, ZERO), "不可出售物品快捷卖出失败")
		ctx.check(bag.has_item(locked), "快捷卖出失败保留原物品")
		locked.allow_sell = true
		ctx.check(Inventory.quick_sell_from(bag, ZERO), "快捷卖出成功")
		ctx.check(not bag.has_item(locked) and locked.sold_count == 1, "快捷卖出销毁并回调")
		Inventory.opened_containers.erase(bag.container_name)
		Warehouse.get_page_container(0).clear()
		shop_data.clear()
	host.close_panel(&"shop")

	ctx.check(InventoryActions.vessel_add(PackedStringArray(["mei_you_deng_vessel"])).ok, "指令发放魂器")
	ctx.check(InventoryActions.vessel_equip(PackedStringArray(["mei_you_deng_vessel"])).ok, "指令装备魂器")
	ctx.check(
			InventoryActions.soul_add(
					PackedStringArray(["bing_cha_ji_soul", ContainerIds.MAIN_INVENTORY])
			).ok,
			"指令向仓库添加魂灵"
	)
	Warehouse.get_page_container(0).clear()
	grid.clear()
	bag.clear()


func _check_section4_e2e(
		ctx: ScenarioContext, host: GameUI, grid: ContainerData, bag: ContainerData
) -> void:
	var tree := host.get_tree()
	var inv_win := Common.ensure_panel(&"inventory") as InventoryWindow
	var char_win := Common.ensure_panel(&"character") as CharacterWindow
	var battle_win := Common.ensure_panel(&"battle") as BattleWindow
	var cube_rig := Common.find_node_in_scene(CubeRig) as CubeRig
	Common.show_window(inv_win)
	Common.show_window(char_win)
	Common.show_window(battle_win)
	inv_win.set_page(Warehouse.PAGE_COUNT - 1)
	await tree.process_frame
	var arena := battle_win.battle_arena
	arena.game.toggle_mute()
	var clock := AutoPauseChecks.FakeClock.new()

	var setup := _setup_section4_vessels(ctx, host, bag, grid)
	await tree.process_frame
	var lamp_b := setup["lamp_b"] as SoulVesselData
	var soul_a := setup["soul_a"] as SoulData

	battle_win.start_battle(_fast_map(2))
	var session := arena.get_battle_session()
	session.set_manual_time(true)
	session.set_monotonic_clock(clock.read)
	session.step_ticks(10)
	var rt_a := SoulRuntimeDB.get_runtime(soul_a)
	var initial_charge := rt_a.ability.charge_units
	var initial_run := session.run_id
	var visual_before := arena.game._presenter._cached_visual_vessels.duplicate()

	await _check_section4_pauses(ctx, tree, arena, clock, setup)
	ctx.equal(session.run_id, initial_run, "自动恢复保持原场次")
	ctx.check(session.step_ticks(5) and rt_a.ability.charge_units > initial_charge, "原场继续推进充能")
	ctx.equal(SoulRuntimeDB.get_runtime(soul_a), rt_a, "移走后仍绑定原运行时")
	ctx.equal(arena.game._presenter._cached_visual_vessels, visual_before, "本场 3D 列表保持不变")

	await _clear_map_and_wait(session, tree)
	ctx.check(session.run_id != initial_run, "通关自动循环后进入新场")
	var next_rt := SoulRuntimeDB.get_runtime(soul_a)
	ctx.check(next_rt != null and next_rt.slot.vessel == lamp_b and next_rt.slot.column == 4, "新场切换至新配置")

	setup["battle_win"] = battle_win
	setup["inv_win"] = inv_win
	setup["cube_rig"] = cube_rig
	setup["grid"] = grid
	setup["bag"] = bag
	await _check_section4_waits_and_save(ctx, host, clock, setup)
	_cleanup_section4(host, battle_win, cube_rig, grid, bag)
	await tree.process_frame


func _setup_section4_vessels(
		ctx: ScenarioContext, host: GameUI, bag: ContainerData, grid: ContainerData
) -> Dictionary:
	var drag := Inventory.drag_controller
	var lamp_a := AutoPauseChecks.make_lamp()
	var lamp_b := AutoPauseChecks.make_lamp()
	var unequipped := AutoPauseChecks.make_lamp()
	var soul_a := AutoPauseChecks.make_soul()
	var soul_b := AutoPauseChecks.make_soul()
	var soul_unused := AutoPauseChecks.make_soul()
	bag.try_add_to_grid(lamp_a, ZERO)
	bag.try_add_to_grid(lamp_b, RIGHT)
	bag.try_add_to_grid(unequipped, FAR)
	bag.try_add_to_grid(soul_a, Vector2i(0, 2))
	bag.try_add_to_grid(soul_b, Vector2i(2, 2))
	unequipped.ensure_contents().add_item(soul_unused)

	ctx.check(drag.pick_from_container(bag, ZERO, ZERO, 48), "拿起首个魂器")
	ctx.check(drag.drop_on_container(grid, ZERO), "装备首个魂器")
	ctx.check(drag.pick_from_container(bag, RIGHT, ZERO, 48), "拿起第二个魂器")
	ctx.check(drag.drop_on_container(grid, RIGHT), "装备第二个魂器")
	var win_a := host.open_vessel_window(lamp_a)
	var win_b := host.open_vessel_window(lamp_b)
	ctx.check(win_a != null and win_b != null, "同时打开两个魂器窗口")
	drag.pick_from_container(bag, Vector2i(0, 2), ZERO, 48)
	drag.drop_on_container(lamp_a.ensure_contents(), ZERO)
	drag.pick_from_container(bag, Vector2i(2, 2), ZERO, 48)
	drag.drop_on_container(lamp_b.ensure_contents(), ZERO)
	return {
		"bag": bag,
		"lamp_a": lamp_a,
		"lamp_b": lamp_b,
		"unequipped": unequipped,
		"soul_a": soul_a,
		"win_a": win_a,
		"win_b": win_b,
	}


func _check_section4_pauses(
		ctx: ScenarioContext,
		tree: SceneTree,
		arena: BattleArena,
		clock: AutoPauseChecks.FakeClock,
		setup: Dictionary
) -> void:
	var bag := setup["bag"] as ContainerData
	var unequipped := setup["unequipped"] as SoulVesselData
	var win_a := setup["win_a"] as SoulVesselWindow
	var win_b := setup["win_b"] as SoulVesselWindow
	var soul_a := setup["soul_a"] as SoulData
	var drag := Inventory.drag_controller
	var session := arena.get_battle_session()
	var hud := arena.ui
	drag.pick_from_container(unequipped.contents, ZERO, ZERO, 48)
	drag.drop_on_container(unequipped.contents, RIGHT)
	drag.pick_from_container(bag, FAR, ZERO, 48)
	drag.drop_on_container(bag, Vector2i(6, 0))
	ctx.check(not session.is_paused(), "整理仓库和未装备魂器不暂停")

	ctx.check(drag.pick_from_container(win_a.get_vessel().contents, ZERO, ZERO, 48), "拿起已装备魂灵")
	await tree.process_frame
	ctx.check(session.is_adjusting() and hud.reset_btn.disabled, "拿起即暂停并禁用重开")
	ctx.check(drag.drop_on_container(win_a.get_vessel().contents, ZERO), "原样放回")
	ctx.equal(session.auto_resume_remaining_ms(), 10000, "原样放回开始 10 秒倒计时")

	drag.pick_from_container(win_a.get_vessel().contents, ZERO, ZERO, 48)
	drag.drop_on_container(win_b.get_vessel().contents, RIGHT)
	ctx.check(win_b.get_vessel().contents.has_item(soul_a), "跨窗口放入另一已装备魂器")
	clock.advance(4000)
	drag.pick_from_container(win_b.get_vessel().contents, RIGHT, ZERO, 48)
	drag.drop_on_container(win_b.get_vessel().contents, FAR)
	ctx.equal(session.auto_resume_remaining_ms(), 10000, "倒计时中再调位重新计满 10 秒")

	clock.advance(9999)
	await tree.process_frame
	ctx.check(session.is_paused(), "9999 毫秒仍保持暂停")
	clock.advance(1)
	await tree.process_frame
	ctx.check(not session.is_paused(), "满 10 秒自动继续本场")


func _check_section4_waits_and_save(
		ctx: ScenarioContext,
		host: GameUI,
		clock: AutoPauseChecks.FakeClock,
		setup: Dictionary
) -> void:
	var battle_win := setup["battle_win"] as BattleWindow
	var inv_win := setup["inv_win"] as InventoryWindow
	var cube_rig := setup["cube_rig"] as CubeRig
	var grid := setup["grid"] as ContainerData
	var bag := setup["bag"] as ContainerData
	var lamp_b := setup["lamp_b"] as SoulVesselData
	var win_b := setup["win_b"] as SoulVesselWindow
	var soul_a := setup["soul_a"] as SoulData
	var tree := host.get_tree()
	var arena := battle_win.battle_arena
	var session := arena.get_battle_session()
	var drag := Inventory.drag_controller
	drag.pick_from_container(win_b.get_vessel().contents, FAR, ZERO, 48)
	drag.drop_on_container(win_b.get_vessel().contents, RIGHT)
	var before_reset := session.run_id
	var stale := session.battle.clock
	arena.reset_run()
	session.set_manual_time(true)
	ctx.check(session.run_id != before_reset and not session.is_paused(), "倒计时内重开立即生效")
	ctx.check(SoulRuntimeDB.get_runtime(soul_a).slot.column == 2, "重开读取最新列位置")
	stale.advance(10.0)

	await _kill_all_enemies(session, tree)
	session.step_ticks(session.battle.ticks_for_seconds(3.0))
	drag.pick_from_container(win_b.get_vessel().contents, RIGHT, ZERO, 48)
	drag.drop_on_container(win_b.get_vessel().contents, FAR)
	ctx.equal(session.session_state, BattleSession.SessionState.MAP_CLEARED_WAIT, "通关等待不追加 10 秒")
	session.step_ticks(session.battle.ticks_for_seconds(2.0))
	ctx.check(SoulRuntimeDB.get_runtime(soul_a).slot.column == 4, "通关等待续等 2 秒后开新场")

	session.battle.player.asc.set_base_value("health", 0.0)
	await tree.process_frame
	for _i in session.battle.ticks_for_seconds(2.0):
		session.battle.clock.advance(session.battle.clock.tick_seconds)
	drag.pick_from_container(win_b.get_vessel().contents, FAR, ZERO, 48)
	drag.drop_on_container(win_b.get_vessel().contents, RIGHT)
	ctx.equal(session.session_state, BattleSession.SessionState.PLAYER_DEAD_WAIT, "死亡等待不追加 10 秒")
	for _i in session.battle.ticks_for_seconds(1.0):
		session.battle.clock.advance(session.battle.clock.tick_seconds)
	ctx.check(SoulRuntimeDB.get_runtime(soul_a).slot.column == 2, "死亡等待续等 1 秒后复活重开")

	arena.start_run(_fast_map(2))
	session.set_manual_time(true)
	ctx.check(Inventory.quick_move_from(grid, ZERO), "快捷卸下魂器触发暂停倒计时")
	cube_rig.flip_to_face(GameFlow.FACE_MENU)
	clock.advance(10000)
	await tree.process_frame
	ctx.check(not session.is_paused(), "非前台面下倒计时到期自动恢复")

	drag.pick_from_container(grid, RIGHT, ZERO, 48)
	drag.drop_on_container(bag, Vector2i(8, 0))
	battle_win.stop_battle()
	ctx.check(not session.is_paused() and SoulRuntimeDB.player_runtimes().is_empty(), "停战无残留状态")

	var storage := MemoryStorage.new()
	var pipeline := SavePipeline.new(storage, [ContainerSaveParticipant.new()])
	var doc := pipeline.collect(12.0)
	grid.clear()
	bag.clear()
	pipeline.apply(doc, true)
	var restored := bag.find_item_data_by_grid(Vector2i(8, 0)) as SoulVesselData
	ctx.check(grid.items.is_empty() and restored != null and restored != lamp_b, "读档恢复位置与新实例")
	if restored != null:
		ctx.equal(restored.ensure_contents().items.size(), 2, "读档保留魂器内两个魂灵")
	inv_win.set_page(0)


func _fast_map(mob_total: int) -> MapItemData:
	var item := AutoPauseChecks.make_map(mob_total)
	item.map_data.mob_interval_seconds = 0.05
	return item


func _clear_map_and_wait(session: BattleSession, tree: SceneTree) -> void:
	await _kill_all_enemies(session, tree)
	session.step_ticks(session.battle.ticks_for_seconds(5.0))


func _kill_all_enemies(session: BattleSession, tree: SceneTree) -> void:
	for _guard in 60:
		if session.session_state == BattleSession.SessionState.MAP_CLEARED_WAIT:
			return
		for enemy in session.battle.enemies.duplicate():
			if enemy != null and not enemy.is_dead:
				enemy.asc.set_base_value("health", 0.0)
		await tree.process_frame
		session.step_ticks(1)


func _fill_all_warehouse_pages() -> Array[ContainerData]:
	var filled: Array[ContainerData] = []
	for page in Warehouse.get_page_containers():
		page.max_items = 1
		page.add_item(ItemData.new())
		filled.append(page)
	return filled


func _clear_warehouse_fillers(pages: Array[ContainerData]) -> void:
	for page in pages:
		page.clear()
		page.max_items = 0


func _cleanup_section4(
		host: GameUI,
		battle_win: BattleWindow,
		cube_rig: CubeRig,
		grid: ContainerData,
		bag: ContainerData
) -> void:
	battle_win.stop_battle()
	host.close_all_panels()
	grid.clear()
	for page in Warehouse.get_page_containers():
		page.clear()
	bag.clear()
	cube_rig.flip_to_face(GameFlow.FACE_ENTRY)


class ProbeStack extends StackableData:
	var cost_count: int = 0
	var sold_count: int = 0
	var allow_buy: bool = true
	var allow_sell: bool = true

	func can_buy() -> bool:
		return allow_buy

	func can_sell() -> bool:
		return allow_sell

	func cost() -> void:
		cost_count += 1

	func sold() -> void:
		sold_count += 1
