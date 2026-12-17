extends ScenarioCase

const Common := preload("res://scripts/test_api/common.gd")


func case_name() -> StringName:
	return &"battle_auto_pause"


func needs_main_scene() -> bool:
	return true


func run(ctx: ScenarioContext) -> void:
	var grid := Equipment.vessel_grid()
	var bag := Warehouse.get_page_container(Warehouse.PAGE_COUNT - 1)
	if grid == null or bag == null or not grid.items.is_empty() or not bag.items.is_empty():
		ctx.check(false, "自动暂停测试需要空的角色栏和仓库末页")
		return
	var battle_win := Common.ensure_panel(&"battle") as BattleWindow
	var inv_win := Common.ensure_panel(&"inventory") as InventoryWindow
	var host := Common.find_node_in_scene(GameUI) as GameUI
	var cube_rig := Common.find_node_in_scene(CubeRig) as CubeRig
	if battle_win == null or inv_win == null or host == null or cube_rig == null:
		ctx.check(false, "找不到主场景的战斗窗口、仓库窗口、GameUI 或 CubeRig")
		return

	var tree := Engine.get_main_loop() as SceneTree
	Common.show_window(battle_win)
	await tree.process_frame
	var arena := battle_win.battle_arena
	var clock := AutoPauseChecks.FakeClock.new()
	arena.game.toggle_mute()

	AutoPauseChecks.check_no_manual_pause(ctx, arena)
	await AutoPauseChecks.check_stopped_adjustment(ctx, arena, grid, bag)
	await AutoPauseChecks.check_cross_run_and_regressions(ctx, arena, clock, grid)
	await _check_live_clock(ctx, arena, clock)
	await AutoPauseChecks.check_trigger_matrix(ctx, arena, clock, bag)
	await _check_countdown_and_preservation(ctx, battle_win, clock, bag)
	await _check_reset_and_lifecycle(ctx, battle_win, tree, clock, bag)
	await _check_wait_freezing(ctx, battle_win, tree, clock, grid)

	_cleanup(battle_win, inv_win, host, grid, bag)
	cube_rig.flip_to_face(GameFlow.FACE_ENTRY)
	await tree.process_frame


func _check_live_clock(
		ctx: ScenarioContext, arena: BattleArena, clock: AutoPauseChecks.FakeClock
) -> void:
	var grid := Equipment.vessel_grid()
	var lamp := AutoPauseChecks.make_lamp()
	var soul := AutoPauseChecks.make_soul()
	lamp.ensure_contents().add_item(soul)
	grid.add_item(lamp)
	arena.start_run(AutoPauseChecks.make_map(3))
	var session := arena.get_battle_session()
	session.set_monotonic_clock(clock.read)
	var tree := arena.get_tree()
	var rt := SoulRuntimeDB.get_runtime(soul)
	session.battle.weather.request_weather(WeatherCatalog.RAIN_WEATHER_ID, 5.0)
	await tree.physics_frame
	await tree.physics_frame
	var before := _capture_snapshot(session, rt)
	ctx.check(not session.battle.clock.manual and before["tick"] > 0, "自然物理帧推进战斗")
	var drag := Inventory.drag_controller
	ctx.check(drag.pick_from_container(grid, Vector2i.ZERO, Vector2i.ZERO, 48), "自然时钟拿起装备")
	await tree.physics_frame
	ctx.check(drag.cancel(), "自然时钟取消调整")
	clock.advance(9999)
	await tree.physics_frame
	await tree.physics_frame
	_assert_snapshot_preserved(ctx, session, rt, before)
	clock.advance(1)
	await tree.physics_frame
	await tree.physics_frame
	ctx.check(session.battle.tick_count() > before["tick"], "到期恢复自然物理帧")
	ctx.check(drag.pick_from_container(grid, Vector2i.ZERO, Vector2i.ZERO, 48), "换图前拿起装备")
	arena.start_run(AutoPauseChecks.make_map(1))
	ctx.check(drag.cancel(), "换图后结束旧拖拽")
	ctx.check(not session.is_paused(), "旧拖拽完成通知不能暂停新场")
	arena.stop_run()
	grid.clear()


func _check_countdown_and_preservation(
		ctx: ScenarioContext,
		battle_win: BattleWindow,
		clock: AutoPauseChecks.FakeClock,
		bag: ContainerData
) -> void:
	var arena := battle_win.battle_arena
	var tree := arena.get_tree()
	var grid := Equipment.vessel_grid()
	grid.clear()
	bag.clear()

	var lamp := AutoPauseChecks.make_lamp()
	var soul := AutoPauseChecks.make_soul()
	lamp.ensure_contents().add_item(soul)
	grid.add_item(lamp)
	arena.start_run(AutoPauseChecks.make_map(3))
	var session := arena.get_battle_session()
	session.set_manual_time(true)
	session.set_monotonic_clock(clock.read)
	session.battle.weather.request_weather(WeatherCatalog.RAIN_WEATHER_ID, 5.0)
	session.step_ticks(session.battle.ticks_for_seconds(0.6))
	session.battle.player.asc.set_base_value("health", 82.0)

	var rt := SoulRuntimeDB.get_runtime(soul)
	var snap := _capture_snapshot(session, rt)
	_trigger_quick_swap(grid, bag)
	await tree.process_frame

	await _verify_countdown_seconds(ctx, arena, tree, clock, int(snap["run_id"]))
	clock.advance(1)
	await tree.process_frame
	ctx.check(not session.is_paused(), "10000 ms 后首次更新恢复原场次")
	ctx.check(not arena.ui.pause_overlay.visible, "自动继续后隐藏暂停图层")
	ctx.check(not arena.ui.banner_lbl.visible, "自动继续后清除提示，不常驻变更文案")
	ctx.check(not bool(session.get_state()["paused"]), "get_state 同步恢复未暂停状态")
	_assert_snapshot_preserved(ctx, session, rt, snap)

	await _check_env_invariance(ctx, battle_win, clock, grid)
	grid.clear()
	bag.clear()


func _capture_snapshot(session: BattleSession, rt: SoulRuntime) -> Dictionary:
	return {
		"run_id": session.run_id,
		"tick": session.battle.tick_count(),
		"hp": session.battle.player.health_attr.current_value,
		"enemies": session.battle.enemy_count(),
		"progress": session.get_map_progress(),
		"charge": rt.ability.charge_seconds(),
		"cooldown": rt.attributes.get_value(SoulAttrKeys.COOLDOWN_MAX),
		"weather_rem": session.battle.weather.remaining_seconds(),
	}


func _assert_snapshot_preserved(
		ctx: ScenarioContext,
		session: BattleSession,
		rt: SoulRuntime,
		snap: Dictionary
) -> void:
	ctx.equal(session.run_id, int(snap["run_id"]), "自动继续保留原场次 ID")
	ctx.equal(session.battle.tick_count(), int(snap["tick"]), "暂停期间未推进且恢复后不补算")
	ctx.equal(session.battle.player.health_attr.current_value, float(snap["hp"]), "保留角色生命")
	ctx.equal(session.battle.enemy_count(), int(snap["enemies"]), "保留场上敌人")
	ctx.equal(session.get_map_progress(), snap["progress"], "保留地图进度")
	ctx.near(rt.ability.charge_seconds(), float(snap["charge"]), 0.001, "保留魂灵充能")
	ctx.near(rt.attributes.get_value(SoulAttrKeys.COOLDOWN_MAX), float(snap["cooldown"]), 0.001, "保留光环冷却")
	ctx.near(session.battle.weather.remaining_seconds(), float(snap["weather_rem"]), 0.001, "保留在途天气效果")


func _verify_countdown_seconds(
		ctx: ScenarioContext,
		arena: BattleArena,
		tree: SceneTree,
		clock: AutoPauseChecks.FakeClock,
		expected_run: int
) -> void:
	var session := arena.get_battle_session()
	var hud := arena.ui
	for sec in range(10, 0, -1):
		await tree.process_frame
		ctx.check(hud.pause_overlay.visible and not hud.banner_lbl.visible, "倒计时显示暂停图层")
		ctx.equal(hud.pause_title_lbl.text, "PAUSED", "倒计时标题为 PAUSED")
		ctx.equal(
				hud.pause_detail_lbl.text,
				"NEW LOADOUT NEXT RUN · RESUME IN %ds" % sec,
				"第 %d 秒倒计时提示应逐秒更新" % sec
		)
		clock.advance(999 if sec == 1 else 1000)
	await tree.process_frame
	ctx.check(session.is_paused(), "推进至 9999 ms 仍保持暂停")
	ctx.equal(session.run_id, expected_run, "9999 ms 时未切换场次")
	ctx.equal(session.auto_resume_remaining_ms(), 1, "9999 ms 时仍剩 1 ms")


func _check_env_invariance(
		ctx: ScenarioContext,
		battle_win: BattleWindow,
		clock: AutoPauseChecks.FakeClock,
		grid: ContainerData
) -> void:
	var inv_win := Common.ensure_panel(&"inventory") as InventoryWindow
	var host := Common.find_node_in_scene(GameUI) as GameUI
	var cube_rig := Common.find_node_in_scene(CubeRig) as CubeRig
	var arena := battle_win.battle_arena
	var tree := arena.get_tree()
	var session := arena.get_battle_session()
	var drag := Inventory.drag_controller

	Engine.time_scale = 0.25
	drag.pick_from_container(grid, Vector2i.ZERO, Vector2i.ZERO, 48)
	drag.drop_on_container(grid, Vector2i(2, 0))
	clock.advance(9999)
	await tree.process_frame
	ctx.check(session.is_paused(), "time_scale=0.25 下 9999 ms 仍暂停")
	clock.advance(1)
	await tree.process_frame
	ctx.check(not session.is_paused(), "time_scale=0.25 下 10000 ms 正常恢复")

	Engine.time_scale = 2.5
	drag.pick_from_container(grid, Vector2i(2, 0), Vector2i.ZERO, 48)
	drag.drop_on_container(grid, Vector2i.ZERO)
	clock.advance(9999)
	await tree.process_frame
	ctx.check(session.is_paused(), "time_scale=2.5 下 9999 ms 仍暂停")
	clock.advance(1)
	await tree.process_frame
	ctx.check(not session.is_paused(), "time_scale=2.5 下 10000 ms 正常恢复")
	Engine.time_scale = 1.0

	Common.show_window(inv_win)
	host.panel_manager.raise(inv_win)
	cube_rig.flip_to_face(GameFlow.FACE_MAP)
	arena.visible = false
	drag.pick_from_container(grid, Vector2i.ZERO, Vector2i.ZERO, 48)
	drag.drop_on_container(grid, Vector2i(2, 0))
	clock.advance(10000)
	await tree.process_frame
	ctx.check(not session.is_paused(), "遮挡、非激活窗口、非前台面与不可见时仍按单调时钟恢复")
	arena.visible = true
	inv_win.hide()
	cube_rig.flip_to_face(GameFlow.FACE_ENTRY)


func _check_reset_and_lifecycle(
		ctx: ScenarioContext,
		battle_win: BattleWindow,
		tree: SceneTree,
		clock: AutoPauseChecks.FakeClock,
		bag: ContainerData
) -> void:
	var arena := battle_win.battle_arena
	var session := arena.get_battle_session()
	var grid := Equipment.vessel_grid()
	grid.clear()
	bag.clear()
	var lamp_a := AutoPauseChecks.make_lamp()
	var lamp_b := AutoPauseChecks.make_lamp()
	grid.add_item(lamp_a)
	bag.add_item(lamp_b)
	arena.start_run(AutoPauseChecks.make_map(2))
	session.set_manual_time(true)
	session.set_monotonic_clock(clock.read)

	_trigger_quick_swap(grid, bag)
	clock.advance(7000)
	var drag := Inventory.drag_controller
	drag.pick_from_container(grid, Vector2i.ZERO, Vector2i.ZERO, 48)
	clock.advance(500)
	drag.drop_on_container(grid, Vector2i(2, 0))
	clock.advance(3000)
	await tree.process_frame
	ctx.check(session.is_paused(), "第 7 秒重新调整使旧截止时间失效")
	clock.advance(7000)
	await tree.process_frame
	ctx.check(not session.is_paused(), "从最后一次完成起计满 10 秒后恢复")

	var starts: Array[int] = []
	var rec := func(_b: BattleManager) -> void: starts.append(session.run_id)
	session.battle_started.connect(rec)
	_trigger_quick_swap(grid, bag)
	clock.advance(3000)
	grid.clear()
	grid.add_item(lamp_b)
	arena.ui.reset_btn.pressed.emit()
	ctx.equal(starts.size(), 1, "倒计时中点击重新开始战斗只启动一次")
	ctx.equal(session.loadout.vessels, [lamp_b], "重开立即使用最新装备")
	ctx.check(not session.is_paused(), "重开后清除旧暂停")
	clock.advance(10000)
	await tree.process_frame
	ctx.equal(starts.size(), 1, "旧倒计时不再触发新场")
	session.battle_started.disconnect(rec)

	_trigger_quick_swap(grid, bag)
	arena.start_run(AutoPauseChecks.make_map(1))
	ctx.check(not session.is_paused(), "换图清理旧计时")

	_trigger_quick_swap(grid, bag)
	battle_win.hide()
	ctx.equal(session.session_state, BattleSession.SessionState.STOPPED, "关闭战斗窗口停止场次")
	ctx.check(not session.is_paused(), "关闭窗口后清理暂停状态")

	Common.show_window(battle_win)
	arena.start_run(AutoPauseChecks.make_map(1))
	session.set_monotonic_clock(clock.read)
	_trigger_quick_swap(grid, bag)
	SaveManager.active_slot_changed.emit(-1)
	ctx.equal(session.session_state, BattleSession.SessionState.STOPPED, "切档退场停止当前场次并清理计时")
	grid.clear()
	bag.clear()


func _check_wait_freezing(
		ctx: ScenarioContext,
		battle_win: BattleWindow,
		tree: SceneTree,
		clock: AutoPauseChecks.FakeClock,
		grid: ContainerData
) -> void:
	Common.show_window(battle_win)
	var arena := battle_win.battle_arena
	grid.clear()
	var lamp := AutoPauseChecks.make_lamp()
	lamp.ensure_contents().add_item(AutoPauseChecks.make_soul())
	arena.start_run(AutoPauseChecks.make_map(0))
	var session := arena.get_battle_session()
	session.set_manual_time(true)
	session.set_monotonic_clock(clock.read)
	var starts: Array[int] = []
	var rec := func(_b: BattleManager) -> void: starts.append(session.run_id)
	session.battle_started.connect(rec)

	await _check_clear_wait_freezing(ctx, arena, clock, lamp, starts)
	await _check_dead_wait_freezing(ctx, arena, tree, lamp, starts)
	await _check_wait_manual_reset(ctx, arena, tree, starts)

	session.battle_started.disconnect(rec)
	grid.clear()


func _check_clear_wait_freezing(
		ctx: ScenarioContext,
		arena: BattleArena,
		clock: AutoPauseChecks.FakeClock,
		lamp: SoulVesselData,
		starts: Array[int]
) -> void:
	var tree := arena.get_tree()
	var grid := Equipment.vessel_grid()
	var session := arena.get_battle_session()
	var tps := session.battle.clock.ticks_per_second
	session.step_ticks(1)
	ctx.equal(session.session_state, BattleSession.SessionState.MAP_CLEARED_WAIT, "进入通关等待")
	session.step_ticks(tps * 3)
	ctx.near(session.wait_remaining, 2.0, 0.001, "通关等 3 秒后剩 2 秒")
	grid.add_item(lamp)
	Inventory.drag_controller.pick_from_container(grid, Vector2i.ZERO, Vector2i.ZERO, 48)
	await tree.process_frame
	ctx.check(arena.ui.reset_btn.disabled, "通关等待调整期间禁用重开")
	ctx.check(arena.ui.pause_overlay.visible and not arena.ui.resume_btn.visible, "通关等待暂停图层隐藏 RESUME")
	ctx.check(arena.ui.pause_title_lbl.text.contains("PAUSED"), "通关等待调整期间标题提示暂停")
	ctx.check(arena.ui.pause_detail_lbl.text.contains("ADJUSTING LOADOUT"), "通关等待调整期间提示调整装备")
	ctx.check(not arena.ui.pause_detail_lbl.text.contains("RESUME IN"), "通关等待不显示 10 秒恢复倒计时")
	clock.advance(15000)
	ctx.check(not session.step_ticks(1), "等待冻结期间不能推进模拟步")
	ctx.near(session.wait_remaining, 2.0, 0.001, "冻结期间剩余等待不变")
	Inventory.drag_controller.drop_on_container(grid, Vector2i(2, 0))
	await tree.process_frame
	ctx.check(not session.is_paused(), "通关等待调整完成后直接恢复原等待，不追加 10 秒")
	session.step_ticks(tps * 2 - 1)
	ctx.check(starts.is_empty(), "只再等 2 秒前未重开")
	session.step_ticks(1)
	ctx.equal(starts.size(), 1, "只再等 2 秒后开场一次")
	ctx.equal(session.loadout.vessels, [lamp], "通关到期后使用最新配置")


func _check_dead_wait_freezing(
		ctx: ScenarioContext,
		arena: BattleArena,
		tree: SceneTree,
		lamp: SoulVesselData,
		starts: Array[int]
) -> void:
	var grid := Equipment.vessel_grid()
	var session := arena.get_battle_session()
	var tps := session.battle.clock.ticks_per_second
	session.set_manual_time(true)
	session.battle.player.asc.set_base_value("health", 0.0)
	await tree.process_frame
	ctx.equal(session.session_state, BattleSession.SessionState.PLAYER_DEAD_WAIT, "进入死亡等待")
	session.step_ticks(tps * 2)
	ctx.near(session.wait_remaining, 1.0, 0.001, "死亡等 2 秒后剩 1 秒")
	var lamp2 := AutoPauseChecks.make_lamp()
	Inventory.drag_controller.pick_from_container(grid, Vector2i(2, 0), Vector2i.ZERO, 48)
	await tree.process_frame
	ctx.check(arena.ui.pause_overlay.visible and not arena.ui.resume_btn.visible, "死亡等待调整显示暂停图层且隐藏 RESUME")
	ctx.check(arena.ui.pause_title_lbl.text.contains("PAUSED"), "死亡等待调整期间标题提示暂停")
	ctx.check(arena.ui.pause_detail_lbl.text.contains("ADJUSTING LOADOUT"), "死亡等待调整期间提示调整装备")
	Inventory.drag_controller.drop_on_container(grid, Vector2i.ZERO)
	grid.add_item(lamp2)
	ctx.check(not session.is_paused(), "死亡等待调整完成后直接恢复原等待，不追加 10 秒")
	session.step_ticks(tps - 1)
	ctx.equal(starts.size(), 1, "死亡只再等 1 秒前未重开")
	session.step_ticks(1)
	ctx.equal(starts.size(), 2, "死亡到期后开场一次")
	ctx.equal(session.loadout.vessels, [lamp, lamp2], "死亡复活使用最新配置")


func _check_wait_manual_reset(
		ctx: ScenarioContext,
		arena: BattleArena,
		tree: SceneTree,
		starts: Array[int]
) -> void:
	var grid := Equipment.vessel_grid()
	var session := arena.get_battle_session()
	session.set_manual_time(true)
	session.step_ticks(1)
	ctx.equal(session.session_state, BattleSession.SessionState.MAP_CLEARED_WAIT, "再次进入通关等待")
	var fresh := AutoPauseChecks.make_lamp()
	grid.clear()
	grid.add_item(fresh)
	await tree.process_frame
	ctx.check(not arena.ui.reset_btn.disabled, "通关等待未拖拽时可点击重开")
	arena.ui.reset_btn.pressed.emit()
	ctx.equal(starts.size(), 3, "等待中手动重开只启动一次")
	ctx.equal(session.loadout.vessels, [fresh], "等待中手动重开使用最新配置")
	session.set_manual_time(true)
	session.battle.player.asc.set_base_value("health", 0.0)
	await tree.process_frame
	ctx.equal(session.session_state, BattleSession.SessionState.PLAYER_DEAD_WAIT, "再次进入死亡等待")
	grid.clear()
	arena.ui.reset_btn.pressed.emit()
	ctx.equal(starts.size(), 4, "死亡等待手动重开只启动一次")
	ctx.check(session.loadout.vessels.is_empty(), "死亡等待手动重开使用最新配置")


func _trigger_quick_swap(grid: ContainerData, bag: ContainerData) -> void:
	Inventory.opened_containers.append(grid.container_name)
	Inventory.opened_containers.append(bag.container_name)
	Inventory.quick_move_from(grid, Vector2i.ZERO)
	Inventory.quick_move_from(bag, Vector2i.ZERO)
	Inventory.opened_containers.erase(grid.container_name)
	Inventory.opened_containers.erase(bag.container_name)


func _cleanup(
		battle_win: BattleWindow,
		inv_win: InventoryWindow,
		host: GameUI,
		grid: ContainerData,
		bag: ContainerData
) -> void:
	Engine.time_scale = 1.0
	if Inventory.has_moving_item():
		Inventory.drag_controller.cancel()
		if Inventory.has_moving_item():
			Inventory.drag_controller.finish()
	var session := battle_win.get_battle_session()
	if session != null:
		session.set_monotonic_clock(Callable())
	battle_win.stop_battle()
	battle_win.hide()
	inv_win.hide()
	host.close_all_panels()
	grid.clear()
	bag.clear()
