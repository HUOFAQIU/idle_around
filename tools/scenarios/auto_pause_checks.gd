class_name AutoPauseChecks
extends RefCounted


static func make_map(mob_total: int = 1) -> MapItemData:
	var map_data := MapData.new()
	map_data.content_id = &"auto_pause_test_map"
	map_data.display_name = "自动暂停测试图"
	map_data.mob_total = mob_total
	if mob_total > 0:
		var mob := MapSpawnPoolEntry.new()
		mob.monster_id = &"green_slime_monster"
		map_data.mob_pool = [mob]
	var item := MapItemData.new()
	item.map_data = map_data
	return item


static func make_lamp() -> SoulVesselData:
	return ContentDB.get_vessel(&"mei_you_deng_vessel").make_instance() as SoulVesselData


static func make_soul() -> SoulData:
	return ContentDB.get_soul(&"bing_cha_ji_soul").make_instance() as SoulData


static func check_no_manual_pause(ctx: ScenarioContext, arena: BattleArena) -> void:
	var hud := arena.ui
	ctx.check(hud.find_child("PauseBtn", true, false) == null, "HUD 不应存在主动暂停按钮")
	ctx.check(not hud.has_signal("toggle_pause_requested"), "HUD 不应保留主动暂停信号")
	ctx.check(not arena.has_method("toggle_pause"), "BattleArena 不应保留 toggle_pause")
	ctx.check(not arena.game.has_method("set_paused"), "BattleSim 不应保留 set_paused")
	ctx.check(hud.reset_btn != null, "应保留重新开始按钮")
	if hud.reset_btn != null:
		ctx.equal(hud.reset_btn.text, "RESTART", "重开按钮文案应为 RESTART")
	ctx.check(hud.pause_overlay != null and not hud.pause_overlay.visible, "未暂停时隐藏暂停图层")
	ctx.check(hud.resume_btn != null and hud.resume_btn.text == "RESUME", "暂停图层应提供 RESUME 按钮")
	ctx.check(
			hud.pause_restart_btn != null and hud.pause_restart_btn.text == "RESTART",
			"暂停图层应提供 RESTART 按钮"
	)
	var forbidden := ["立即继续", "主动暂停", "恢复战斗", "PAUSE"]
	for node in hud.find_children("*", "Button", true, false):
		var btn := node as Button
		for kw in forbidden:
			ctx.check(not btn.text.contains(kw), "不应存在主动暂停按钮：%s" % btn.text)


static func check_stopped_adjustment(
		ctx: ScenarioContext,
		arena: BattleArena,
		grid: ContainerData,
		bag: ContainerData
) -> void:
	arena.stop_run()
	await arena.get_tree().process_frame
	var session := arena.get_battle_session()
	ctx.check(arena.ui.reset_btn.disabled, "停战态禁用重开按钮")
	ctx.equal(session.get_state().get("session_state"), "STOPPED", "停战态快照包含 STOPPED")
	ctx.check(arena.game.soldier_dead, "停战态隐藏空战场玩家血条")
	var lamp := make_lamp()
	grid.add_item(lamp)
	var drag := Inventory.drag_controller
	ctx.check(drag.pick_from_container(grid, Vector2i.ZERO, Vector2i.ZERO, 48), "停战时可拿起装备")
	ctx.check(drag.drop_on_container(bag, Vector2i.ZERO), "停战时可放回仓库")
	ctx.check(session != null and not session.is_paused(), "无活跃场次时不创建暂停")
	ctx.equal(session.auto_resume_remaining_ms(), 0, "无活跃场次时不创建倒计时")
	grid.clear()
	bag.clear()


static func check_cross_run_and_regressions(
		ctx: ScenarioContext,
		arena: BattleArena,
		clock: FakeClock,
		grid: ContainerData
) -> void:
	var tree := arena.get_tree()
	grid.clear()
	var lamp := make_lamp()
	grid.add_item(lamp)
	var drag := Inventory.drag_controller
	arena.stop_run()
	ctx.check(drag.pick_from_container(grid, Vector2i.ZERO, Vector2i.ZERO, 48), "停战态拿起战斗装备")
	arena.start_run(make_map(2))
	var session := arena.get_battle_session()
	session.set_manual_time(true)
	session.set_monotonic_clock(clock.read)
	ctx.check(drag.drop_on_container(grid, Vector2i.ZERO), "开战后放入战斗栏")
	ctx.check(session.is_resume_countdown(), "跨停战边界放入战斗栏触发 10 秒倒计时")
	await tree.process_frame
	ctx.check(arena.ui.weather_btn.disabled, "暂停时禁用天气按钮")
	var weather_before := session.battle.weather.active_id()
	arena.toggle_weather()
	ctx.equal(session.battle.weather.active_id(), weather_before, "暂停时切换天气无效")

	arena.start_run(make_map(0))
	session.set_manual_time(true)
	session.set_monotonic_clock(clock.read)
	session.step_ticks(1)
	ctx.equal(session.session_state, BattleSession.SessionState.MAP_CLEARED_WAIT, "空图进入通关等待")
	ctx.check(not session.battle.is_running, "通关等待期间停止模拟运行")
	ctx.equal(arena.game.get_progress_label(), "CLEARED", "通关等待显示 CLEARED")

	arena.start_run(make_map(2))
	session.set_manual_time(true)
	ctx.check(session.spawn_monster_for_test(&"green_slime_monster"), "生成测试怪用于静默吞噬")
	var enemy: BattleUnit = session.battle.enemies[0]
	session.battle.absorb_enemy_silent(enemy)
	ctx.check(enemy.is_dead, "静默吞噬后标记死亡")
	ctx.check(enemy.asc.has_tag(GameplayTags.State_Dead), "静默吞噬同步 State_Dead 标签")
	arena.stop_run()
	grid.clear()


static func check_trigger_matrix(
		ctx: ScenarioContext,
		arena: BattleArena,
		clock: FakeClock,
		bag: ContainerData
) -> void:
	var grid := Equipment.vessel_grid()
	var equipped := make_lamp()
	var backup := make_lamp()
	var unequipped := make_lamp()
	var tool := make_lamp()
	tool.vessel_kind = "TOOL"
	grid.add_item(equipped)
	grid.try_add_to_grid(backup, Vector2i(2, 0))
	bag.add_item(unequipped)
	bag.try_add_to_grid(tool, Vector2i(2, 0))
	unequipped.ensure_contents().add_item(make_soul())
	tool.ensure_contents()
	equipped.ensure_contents().add_item(make_soul())

	arena.start_run(make_map(3))
	var session := arena.get_battle_session()
	session.set_manual_time(true)
	session.set_monotonic_clock(clock.read)
	await arena.get_tree().process_frame

	_check_non_triggers(ctx, session, bag, unequipped, tool)
	await _check_drag_and_hold(ctx, arena, clock, bag, equipped)
	await _check_manual_resume(ctx, arena, clock, grid)
	await _check_continuous_swap(ctx, arena, clock, bag)
	await _check_cancel_and_quick(ctx, arena, clock, bag, equipped)

	grid.clear()
	bag.clear()


static func _check_non_triggers(
		ctx: ScenarioContext,
		session: BattleSession,
		bag: ContainerData,
		unequipped: SoulVesselData,
		tool: SoulVesselData
) -> void:
	var grid := Equipment.vessel_grid()
	var drag := Inventory.drag_controller
	Inventory.inventory_service.use_item_in(bag, Vector2i.ZERO)
	Inventory.inventory_service.add_template(bag, ContentDB.get_vessel(&"mei_you_deng_vessel"))
	ctx.check(drag.pick_from_container(bag, Vector2i(4, 0), Vector2i.ZERO, 48), "仓库拿起")
	ctx.check(not session.is_paused(), "从仓库拿起不暂停")
	ctx.check(not drag.drop_on_container(grid, Vector2i.LEFT), "仓库侧非法放置失败")
	ctx.check(not session.is_paused(), "放置失败不暂停")
	ctx.check(drag.drop_on_container(bag, Vector2i(6, 0)), "仓库内整理放置")
	ctx.check(drag.pick_from_container(unequipped.contents, Vector2i.ZERO, Vector2i.ZERO, 48), "拿起未装备魂器内魂灵")
	ctx.check(drag.drop_on_container(tool.contents, Vector2i.ZERO), "放入工具魂器")
	ctx.check(not session.is_paused(), "仓库、未装备与工具魂器调整均不暂停")


static func _check_drag_and_hold(
		ctx: ScenarioContext,
		arena: BattleArena,
		clock: FakeClock,
		bag: ContainerData,
		equipped: SoulVesselData
) -> void:
	var tree := arena.get_tree()
	var grid := Equipment.vessel_grid()
	var drag := Inventory.drag_controller
	var session := arena.get_battle_session()
	var hud := arena.ui
	var run_before := session.run_id
	ctx.check(drag.pick_from_container(equipped.contents, Vector2i.ZERO, Vector2i.ZERO, 48), "从已装备魂器拿起魂灵")
	await tree.process_frame
	ctx.check(session.is_adjusting() and session.is_paused(), "从战斗装备容器拿起立即暂停")
	ctx.check(not tree.paused, "仅暂停战斗模拟，SceneTree 保持运行")
	ctx.check(hud.pause_overlay.visible and not hud.banner_lbl.visible, "调整中显示暂停图层并隐藏顶部提示")
	ctx.equal(hud.pause_title_lbl.text, "PAUSED", "调整中暂停标题为 PAUSED")
	ctx.equal(hud.pause_detail_lbl.text, "ADJUSTING LOADOUT", "调整中暂停说明为 ADJUSTING LOADOUT")
	ctx.check(hud.reset_btn.disabled and hud.pause_restart_btn.disabled, "拖拽期间禁用重新开始按钮")
	ctx.check(hud.resume_btn.visible and hud.resume_btn.disabled, "拖拽期间禁用继续按钮")
	hud.resume_btn.pressed.emit()
	ctx.check(session.is_adjusting(), "拖拽期间点击 RESUME 不得提前恢复")
	arena.reset_run()
	ctx.equal(session.run_id, run_before, "调整中调用 reset_run 不得重开")

	clock.advance(15000)
	await tree.process_frame
	ctx.check(session.is_adjusting(), "手持期间超过 10 秒也不进入倒计时或恢复")
	ctx.check(not session.step_ticks(1), "调整暂停期间禁止推进模拟步")
	ctx.check(not drag.pick_from_container(bag, Vector2i(6, 0), Vector2i.ZERO, 48), "已有手持时不可另起拖拽")
	ctx.check(drag.drop_on_container(bag, Vector2i(0, 2)), "手持期间可正常操作仓库并放下")
	await tree.process_frame
	ctx.check(session.is_resume_countdown(), "卸到仓库后完成调整并进入 10 秒倒计时")
	ctx.equal(session.auto_resume_remaining_seconds(), 10, "完成瞬间开始 10 秒倒计时")

	ctx.check(drag.pick_from_container(bag, Vector2i(0, 2), Vector2i.ZERO, 48), "从仓库拿起魂灵")
	ctx.check(drag.drop_on_container(equipped.contents, Vector2i.ZERO), "成功放入已装备魂器")
	ctx.check(session.is_resume_countdown(), "从仓库成功放入战斗装备触发 10 秒倒计时")

	clock.advance(3000)
	ctx.check(drag.pick_from_container(bag, Vector2i(6, 0), Vector2i.ZERO, 48), "倒计时中拿起仓库物品")
	ctx.check(drag.drop_on_container(bag, Vector2i(4, 0)), "倒计时中在仓库整理")
	ctx.equal(session.auto_resume_remaining_ms(), 7000, "仓库整理不重置 10 秒倒计时")

	ctx.check(drag.pick_from_container(grid, Vector2i.ZERO, Vector2i.ZERO, 48), "同栏拿起")
	ctx.check(drag.drop_on_container(grid, Vector2i(4, 0)), "同栏平移")
	ctx.equal(session.auto_resume_remaining_ms(), 10000, "同栏平移重新计满 10 秒")

	ctx.check(drag.pick_from_container(grid, Vector2i(4, 0), Vector2i.ZERO, 48), "原位拿起")
	ctx.check(drag.drop_on_container(grid, Vector2i(4, 0)), "原样放回")
	ctx.equal(session.auto_resume_remaining_ms(), 10000, "原样放回重新计满 10 秒")

	clock.advance(10000)
	await tree.process_frame
	ctx.check(not session.is_paused(), "10 秒后后恢复")
	ctx.check(not hud.pause_overlay.visible, "恢复后隐藏暂停图层")


static func _check_manual_resume(
		ctx: ScenarioContext,
		arena: BattleArena,
		clock: FakeClock,
		grid: ContainerData
) -> void:
	var tree := arena.get_tree()
	var session := arena.get_battle_session()
	var hud := arena.ui
	var drag := Inventory.drag_controller
	var run_before := session.run_id
	ctx.check(drag.pick_from_container(grid, Vector2i(4, 0), Vector2i.ZERO, 48), "拿起测立即继续")
	ctx.check(drag.drop_on_container(grid, Vector2i(4, 0)), "放回进入倒计时")
	await tree.process_frame
	ctx.check(hud.pause_overlay.visible, "倒计时期间显示暂停图层")
	ctx.check(hud.resume_btn.visible and not hud.resume_btn.disabled, "倒计时期间可点击 RESUME")
	ctx.check(not hud.pause_restart_btn.disabled, "倒计时期间可点击 RESTART")
	clock.advance(2000)
	hud.resume_btn.pressed.emit()
	await tree.process_frame
	ctx.check(not session.is_paused(), "点击 RESUME 立即恢复战斗")
	ctx.equal(session.run_id, run_before, "点击 RESUME 保留原场次")
	ctx.check(not hud.pause_overlay.visible, "点击 RESUME 后隐藏暂停图层")


static func _check_continuous_swap(
		ctx: ScenarioContext,
		arena: BattleArena,
		clock: FakeClock,
		bag: ContainerData
) -> void:
	var tree := arena.get_tree()
	var grid := Equipment.vessel_grid()
	var drag := Inventory.drag_controller
	var session := arena.get_battle_session()
	var hud := arena.ui
	ctx.check(drag.pick_from_container(bag, Vector2i(4, 0), Vector2i.ZERO, 48), "连续交换从仓库拿起")
	ctx.check(drag.drop_on_container(grid, Vector2i(4, 0)), "连续交换首次换出战斗魂器")
	ctx.check(drag.drop_on_container(grid, Vector2i(2, 0) + drag.moving_item_offset), "连续交换二次换出")
	await tree.process_frame
	ctx.check(session.is_adjusting() and hud.reset_btn.disabled, "连续交换手持中应保持调整暂停并禁用重开")
	clock.advance(12000)
	await tree.process_frame
	ctx.check(session.is_adjusting() and hud.reset_btn.disabled, "连续交换仍手持超过 10 秒仍保持调整暂停且禁用重开")
	ctx.check(drag.drop_on_container(bag, Vector2i(4, 0) + drag.moving_item_offset), "连续交换放回仓库")
	ctx.check(session.is_resume_countdown(), "连续交换放妥后进入 10 秒倒计时")
	clock.advance(10000)
	await tree.process_frame
	ctx.check(not session.is_paused(), "连续交换倒计时结束恢复")


static func _check_cancel_and_quick(
		ctx: ScenarioContext,
		arena: BattleArena,
		clock: FakeClock,
		bag: ContainerData,
		equipped: SoulVesselData
) -> void:
	var tree := arena.get_tree()
	var grid := Equipment.vessel_grid()
	var drag := Inventory.drag_controller
	var session := arena.get_battle_session()
	var hud := arena.ui
	var inner := equipped.contents
	inner.max_items = 1
	ctx.check(drag.pick_from_container(inner, Vector2i.ZERO, Vector2i.ZERO, 48), "拿起已装备魂灵准备测取消")
	inner.add_item(make_soul())
	ctx.check(not drag.cancel(), "来源满时取消失败")
	clock.advance(12000)
	await tree.process_frame
	ctx.check(session.is_adjusting() and hud.reset_btn.disabled, "取消失败仍手持时继续等待且禁用重开")
	inner.clear()
	ctx.check(drag.cancel(), "腾出位置后取消成功")
	ctx.equal(session.auto_resume_remaining_ms(), 10000, "取消恢复成功重新计满 10 秒")
	clock.advance(10000)
	await tree.process_frame
	ctx.check(not session.is_paused(), "恢复后继续")

	ctx.check(not Inventory.quick_move_from(bag, Vector2i(4, 0)), "关闭目标快捷移动失败")
	ctx.check(not session.is_paused(), "快捷移动失败不触发暂停")
	Inventory.opened_containers.append(grid.container_name)
	Inventory.opened_containers.append(bag.container_name)
	ctx.check(Inventory.quick_move_from(bag, Vector2i(4, 0)), "快捷装备成功")
	ctx.equal(session.auto_resume_remaining_ms(), 10000, "快捷装备直接开始 10 秒倒计时")
	clock.advance(4000)
	ctx.check(Inventory.quick_move_from(grid, Vector2i(4, 0)), "快捷卸下成功")
	ctx.equal(session.auto_resume_remaining_ms(), 10000, "快捷卸下重置为 10 秒倒计时")
	Inventory.opened_containers.erase(grid.container_name)
	Inventory.opened_containers.erase(bag.container_name)
	clock.advance(10000)
	await tree.process_frame
	ctx.check(not session.is_paused(), "快捷操作倒计时结束恢复")


class FakeClock extends RefCounted:
	var now_ms: int = 1000

	func read() -> int:
		return now_ms

	func advance(ms: int) -> void:
		now_ms += ms
