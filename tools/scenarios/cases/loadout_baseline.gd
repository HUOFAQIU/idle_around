extends ScenarioCase


func case_name() -> StringName:
	return &"loadout_baseline"


func run(ctx: ScenarioContext) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var session := BattleSession.new()
	session.units_root = Node.new()
	session.add_child(session.units_root)
	tree.root.add_child.call_deferred(session)
	await tree.process_frame
	_check_loadout(ctx, session)
	await tree.process_frame
	var empty_map := MapItemData.new()
	empty_map.map_data = MapData.new()
	session.start([], empty_map)
	session.set_manual_time(true)
	session.step_ticks(1)
	await _check_wait(ctx, session, BattleSession.SessionState.MAP_CLEARED_WAIT, 5)
	session.start([], null)
	session.set_manual_time(true)
	session.battle.player.asc.set_base_value("health", 0.0)
	await tree.process_frame
	await _check_wait(ctx, session, BattleSession.SessionState.PLAYER_DEAD_WAIT, 3)
	session.stop()
	session.queue_free()
	await tree.process_frame


func _check_loadout(ctx: ScenarioContext, session: BattleSession) -> void:
	var grid := ContainerData.new("baseline_equipment", 9, 2, ["VESSEL"])
	var lamp := ContentDB.get_vessel(&"mei_you_deng_vessel")
	var left := lamp.make_instance() as SoulVesselData
	var right := lamp.make_instance() as SoulVesselData
	var template := ContentDB.get_soul(&"bing_cha_ji_soul")
	var first := template.make_instance() as SoulData
	var second := template.make_instance() as SoulData
	var third := template.make_instance() as SoulData
	grid.try_add_to_grid(right, Vector2i(5, 0))
	grid.try_add_to_grid(left, Vector2i.ZERO)
	left.ensure_contents().try_add_to_grid(second, Vector2i(3, 0))
	left.contents.try_add_to_grid(first, Vector2i.ZERO)
	right.ensure_contents().try_add_to_grid(third, Vector2i.ZERO)
	var slots := SoulVesselData.collect_combat_slots(Equipment.combat_vessels_in(grid))
	ctx.equal(slots.size(), 3, "收集两件魂器内的三个魂灵")
	if slots.size() != 3:
		return
	ctx.check(first != second and second != third and first != third, "同模板魂灵身份独立")
	ctx.equal([slots[0].soul, slots[1].soul, slots[2].soul], [first, second, third], "按位置而非插入顺序参战")
	ctx.equal([slots[0].column, slots[1].column, slots[2].column], [0, 3, 0], "各魂器内独立计列")
	session.start(slots, null)
	session.set_manual_time(true)
	ctx.equal(session.session_state, BattleSession.SessionState.RUNNING, "开战进入运行态")
	for i in slots.size():
		var slot := slots[i]
		var vessel := left if i < 2 else right
		ctx.equal(slot.vessel, vessel, "魂器归属")
		ctx.equal(slot.container_name, vessel.contents.container_name, "槽位容器名")
		ctx.equal(slot.width, 2, "保留中型魂灵宽度")
		var runtime := SoulRuntimeDB.get_runtime(slot.soul)
		ctx.check(runtime != null and runtime.slot == slot, "按实例查到对应槽位")
		ctx.equal(runtime, session.battle.player.runtime_for_source_index(i), "运行时与来源索引一致")
	session.stop()
	for slot in slots:
		ctx.check(SoulRuntimeDB.get_runtime(slot.soul) == null, "结束后清除运行时绑定")


func _check_wait(
		ctx: ScenarioContext,
		session: BattleSession,
		state: BattleSession.SessionState,
		seconds: int
) -> void:
	ctx.equal(session.session_state, state, "进入预期等待阶段")
	var original_id := session.run_id
	var starts: Array[int] = []
	var record_start := func(_battle: BattleManager) -> void:
		starts.append(session.run_id)
		ctx.equal(session.session_state, BattleSession.SessionState.RUNNING, "新场启动时为运行态")
	session.battle_started.connect(record_start)
	var clock := session.battle.clock
	var total := seconds * clock.ticks_per_second
	var elapsed := (seconds - 1) * clock.ticks_per_second
	_advance_wait(ctx, session, elapsed)
	ctx.equal(session.run_id, original_id, "剩余一秒时仍是原场次")
	var tree := Engine.get_main_loop() as SceneTree
	var before := Time.get_ticks_usec()
	await tree.process_frame
	await tree.process_frame
	var real_us := Time.get_ticks_usec() - before
	ctx.check(real_us > 0, "等待期间真实时间已推进")
	print("WAIT_BASELINE run=%d state=%d elapsed_ticks=%d remaining_ticks=%d real_us=%d" % [
		original_id, state, elapsed, total - elapsed, real_us,
	])
	_advance_wait(ctx, session, total - elapsed - 1)
	ctx.equal(session.run_id, original_id, "真实帧不消耗手动时钟的等待时间")
	ctx.equal(session.session_state, state, "最后一帧之前仍在等待")
	ctx.check(starts.is_empty(), "截止前没有启动新场")
	_advance_wait(ctx, session, 1)
	ctx.check(session.run_id != original_id, "等待到期后切换场次")
	ctx.equal(starts, [session.run_id], "到期只启动一场")
	session.battle_started.disconnect(record_start)


func _advance_wait(ctx: ScenarioContext, session: BattleSession, ticks: int) -> void:
	if session.session_state == BattleSession.SessionState.PLAYER_DEAD_WAIT:
		# why: 角色死亡后管理器已停止，step_ticks 不再推进，复活协程仍监听时钟。
		var clock := session.battle.clock
		ctx.check(clock.manual and not session.battle.is_running, "死亡等待只推进手动时钟")
		for i in ticks:
			clock.advance(clock.tick_seconds)
	else:
		ctx.check(session.step_ticks(ticks), "通关等待推进完整模拟步")
