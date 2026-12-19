extends ScenarioCase

const ARENA_SCENE: PackedScene = preload("res://windows/Battle/scenes/battle_arena.tscn")


func case_name() -> StringName:
	return &"battle_fei_fu"


func run(ctx: ScenarioContext) -> void:
	var template := ContentDB.get_soul(&"fei_fu_soul")
	ctx.check(template != null, "已加载 fei_fu_soul")
	if template == null:
		return

	_test_metadata_and_tooltip(ctx, template)
	_test_axe_throw_cue_fx(ctx)
	await _test_click_combat_range_and_rate_limit(ctx, template)
	await _test_hover_outline_and_ray_pick(ctx)


func _test_metadata_and_tooltip(ctx: ScenarioContext, template: SoulData) -> void:
	ctx.equal(template.item_name, "飞斧", "飞斧名称正确")
	ctx.equal(template.columns, 2, "飞斧宽 2 格")
	ctx.equal(template.rows, 2, "飞斧高 2 格")
	ctx.equal(template.use_ring_mask(), 63, "飞斧范围为 (近一，中三)")
	ctx.check(template.types.has(&"Soul.types.Weapon"), "飞斧包含武器类型")
	ctx.check(template.declared_cues().has(&"Cue.Combat.AxeSlash"), "飞斧声明 Cue.Combat.AxeSlash")

	var min_soul := template.make_instance() as SoulData
	min_soul.emotions = {&"damage": 0}
	var min_tip := SoulTooltip.build(min_soul, TooltipText.Format.PLAIN)
	ctx.check(min_tip.contains("[中型][武器]"), "飞斧 Tooltip 显示 [中型][武器]")
	ctx.check(min_tip.contains("使用范围：(近一，中三)"), "飞斧 Tooltip 显示 (近一，中三)")
	ctx.check(min_tip.contains("< 点击 >"), "飞斧 Tooltip 显示 < 点击 >")
	ctx.check(min_tip.contains("> 造成 10 点伤害"), "飞斧 0% 伤害情绪 Tooltip 显示 10")
	ctx.check(not min_tip.contains("{") and not min_tip.contains("}"), "Tooltip 无残留占位符")

	var mid_soul := template.make_instance() as SoulData
	mid_soul.emotions = {&"damage": 50}
	var mid_tip := SoulTooltip.build(mid_soul, TooltipText.Format.PLAIN)
	ctx.check(mid_tip.contains("> 造成 30 点伤害"), "飞斧 50% 伤害情绪 Tooltip 显示 30")

	var max_soul := template.make_instance() as SoulData
	max_soul.emotions = {&"damage": 100}
	var max_tip := SoulTooltip.build(max_soul, TooltipText.Format.PLAIN)
	ctx.check(max_tip.contains("> 造成 50 点伤害"), "飞斧 100% 伤害情绪 Tooltip 显示 50")

	var max_bb := SoulTooltip.build(max_soul, TooltipText.Format.BBCODE)
	ctx.check(
			max_bb.contains("[font_size=%d]< 点击 >[/font_size]" % TooltipText.COOLDOWN_FONT_SIZE),
			"< 点击 > 使用标题字号强调"
	)

	var vessel := ContentDB.get_vessel(&"mei_you_deng_vessel").make_instance() as SoulVesselData
	var vessel_soul := template.make_instance() as SoulData
	vessel_soul.emotions = {&"damage": 100}
	vessel.ensure_contents().add_item(vessel_soul)
	var vessel_preview := SoulPreview.for_vessels(vessel_soul, [vessel])
	var vessel_tip := SoulTooltip.build(
			vessel_soul, TooltipText.Format.PLAIN, vessel_preview
	)
	ctx.check(vessel_tip.contains("60 点伤害"), "煤油灯内飞斧 Tooltip 反映 +10 伤害为 60")


func _test_click_combat_range_and_rate_limit(
		ctx: ScenarioContext, template: SoulData
) -> void:
	var host := Node.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(host)
	await tree.process_frame

	var units_root := Node.new()
	units_root.name = "UnitsRoot"
	host.add_child(units_root)

	var session := BattleSession.new()
	session.name = "TestFeiFuSession"
	session.units_root = units_root
	host.add_child(session)
	await tree.process_frame

	var vessel := ContentDB.get_vessel(&"mei_you_deng_vessel").make_instance() as SoulVesselData
	var soul := template.make_instance() as SoulData
	soul.emotions = {&"damage": 100}
	vessel.ensure_contents().add_item(soul)
	var slots := BattleLoadoutBuilder.collect_combat_slots([vessel])

	session.start_with_slots(slots, null)
	session.set_manual_time(true)

	var battle := session.battle
	if battle == null or battle.player == null:
		ctx.check(false, "飞斧测试战斗会话启动成功")
		session.stop()
		host.queue_free()
		return

	battle.player.position = Vector2.ZERO
	battle.player.body_radius = 6.0
	for _i in range(3):
		session.spawn_monster_for_test(&"green_slime_monster")

	_prepare_enemies(battle)
	var e_near := battle.enemies[0]
	var e_mid := battle.enemies[1]
	var e_far := battle.enemies[2]
	e_near.position = Vector2(50.0, 0.0)
	e_mid.position = Vector2(125.0, 0.0)
	e_far.position = Vector2(180.0, 0.0)
	for enemy in battle.enemies:
		battle.spatial.update(enemy)

	var rt := battle.player.loadout[0]
	_check_range_and_target(ctx, battle, rt, [e_near, e_mid, e_far])
	_check_20_unit_lock_cap(ctx, session, battle, rt, e_mid)

	session.stop()
	host.queue_free()
	await tree.process_frame


func _prepare_enemies(battle: BattleManager) -> void:
	for enemy in battle.enemies:
		enemy.body_radius = 6.0
		enemy.max_health = 1000.0
		enemy.max_health_attr.base_value = 1000.0
		enemy.max_health_attr.current_value = 1000.0
		enemy.health_attr.base_value = 1000.0
		enemy.health_attr.current_value = 1000.0


func _check_range_and_target(
		ctx: ScenarioContext,
		battle: BattleManager,
		rt: SoulRuntime,
		targets: Array[BattleUnit]
) -> void:
	var e_near := targets[0]
	var e_mid := targets[1]
	var e_far := targets[2]
	UnitTriggerDispatcher.dispatch_enemy_clicked(battle, e_far)
	ctx.near(e_far.health_attr.current_value, 1000.0, 0.01, "超出中三范围的远环敌人点击不受伤")
	ctx.equal(int(rt.counters.get("triggers_fired", 0)), 0, "超范围点击不触发且不消耗激活锁")

	UnitTriggerDispatcher.dispatch_enemy_clicked(battle, e_near)
	ctx.near(e_near.health_attr.current_value, 940.0, 0.01, "范围内点击命中目标并造成 60 点伤害")
	ctx.near(e_mid.health_attr.current_value, 1000.0, 0.01, "未点击的敌人不受伤害")
	ctx.equal(int(rt.counters.get("triggers_fired", 0)), 1, "首次有效点击触发 1 次")


func _check_20_unit_lock_cap(
		ctx: ScenarioContext,
		session: BattleSession,
		battle: BattleManager,
		rt: SoulRuntime,
		e_mid: BattleUnit
) -> void:
	var hp_before := e_mid.health_attr.current_value
	for _t in range(9):
		session.step_ticks(1)
		UnitTriggerDispatcher.dispatch_enemy_clicked(battle, e_mid)
	ctx.equal(int(rt.counters.get("triggers_fired", 0)), 1, "20 刻内连点被激活锁拦截")
	ctx.near(e_mid.health_attr.current_value, hp_before, 0.01, "锁定期间目标未掉血")

	session.step_ticks(1)
	UnitTriggerDispatcher.dispatch_enemy_clicked(battle, e_mid)
	ctx.equal(int(rt.counters.get("triggers_fired", 0)), 2, "满 20 刻（10 帧）后可再次触发")
	ctx.near(e_mid.health_attr.current_value, hp_before - 60.0, 0.01, "解封后命中造成 60 点伤害")

	session.step_ticks(10)
	var start_triggers := int(rt.counters.get("triggers_fired", 0))
	var ticks_per_sec := battle.ticks_for_seconds(1.0)
	for tick in range(ticks_per_sec):
		UnitTriggerDispatcher.dispatch_enemy_clicked(battle, e_mid)
		if tick < ticks_per_sec - 1:
			session.step_ticks(1)
	var fired_in_sec := int(rt.counters.get("triggers_fired", 0)) - start_triggers
	ctx.equal(fired_in_sec, 6, "连续狂点 1 秒最多触发 6 次（20 刻上限）")


func _test_hover_outline_and_ray_pick(ctx: ScenarioContext) -> void:
	var host := Control.new()
	host.size = Vector2(960, 540)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(host)
	await tree.process_frame

	var arena := ARENA_SCENE.instantiate() as BattleArena
	arena.set_anchors_preset(Control.PRESET_FULL_RECT)
	arena.size = Vector2(960, 540)
	host.add_child(arena)
	await tree.process_frame

	var map_data := ContentDB.get_map(&"forest_map")
	var map_item := MapItemData.new()
	map_item.map_data = map_data
	arena.start_run(map_item)
	var session := arena.get_battle_session()
	session.set_manual_time(true)
	session.spawn_monster_for_test(&"green_slime_monster")
	var battle := session.battle
	var enemy := battle.enemies[0]
	enemy.position = Vector2(45.0, 0.0)
	battle.spatial.update(enemy)

	arena.view_3d.step_visuals(0.016, false)
	await tree.process_frame

	var pos3 := arena.game.get_unit_pos_3d(enemy)
	var aim_3d := pos3 + Vector3(0.0, maxf(enemy.hit_height * 0.5, 0.35), 0.0)
	var screen_pt := arena.view_3d.world_to_screen(aim_3d)
	var ray := arena.view_3d.screen_to_ray(screen_pt)
	var picked := arena.game.pick_enemy_at_ray(ray["origin"] as Vector3, ray["dir"] as Vector3)
	ctx.equal(picked, enemy, "射线拾取应命中屏幕投影处的怪物")

	arena.view_3d.set_hovered_enemy(enemy, pos3)
	ctx.check(arena.view_3d.is_hover_outline_visible(), "悬停怪物时方案 B 轮廓图层可见")
	ctx.equal(arena.view_3d.get_hovered_enemy(), enemy, "悬停轮廓目标与拾取怪物一致")

	arena.view_3d.clear_hovered_enemy()
	ctx.check(not arena.view_3d.is_hover_outline_visible(), "清空悬停后轮廓图层隐藏")

	arena.stop_run()
	host.queue_free()
	await tree.process_frame


func _test_axe_throw_cue_fx(ctx: ScenarioContext) -> void:
	var cue_def := BattleCuePresets.get_def("Cue.Combat.AxeSlash")
	ctx.check(cue_def != null, "Cue.Combat.AxeSlash 预设可加载")
	if cue_def == null:
		return
	ctx.equal(cue_def.kind, BattleCueDef.Kind.AXE_THROW, "飞斧 Cue 使用 AXE_THROW 类型")

	var fx_host := Node3D.new()
	var particles := FxParticlesPool.new()
	particles.init(fx_host)
	var axe_pool := FxAxePool.new()
	axe_pool.init(fx_host)

	var impact_hits := [0]
	var on_impact := func(_hit_pos: Vector3) -> void:
		impact_hits[0] += 1

	axe_pool.spawn(Vector3(0.0, 1.1, 0.0), Vector3(6.0, 0.75, 0.0), cue_def, 1.0)
	ctx.equal(axe_pool.active_axe_count(), 1, "飞斧生成后有 1 个激活飞斧")
	ctx.equal(axe_pool.active_chop_count(), 0, "飞斧未命中前无劈斩刀光")

	axe_pool.step(0.05, particles, on_impact)
	ctx.equal(axe_pool.active_axe_count(), 1, "飞行中飞斧保持激活")
	ctx.equal(axe_pool.active_chop_count(), 0, "飞行中尚未触发劈斩刀光")
	ctx.equal(int(impact_hits[0]), 0, "飞行中尚未触发命中回调")

	axe_pool.step(0.10, particles, on_impact)
	ctx.equal(int(impact_hits[0]), 1, "飞抵目标后触发 1 次命中回调")
	ctx.equal(axe_pool.active_chop_count(), 1, "飞抵目标后生成 1 道重劈刀光")

	for _i in range(10):
		axe_pool.step(0.05, particles, on_impact)
	ctx.equal(int(impact_hits[0]), 1, "弹开收尾阶段不重复触发命中")
	ctx.equal(axe_pool.active_axe_count(), 0, "弹开收尾结束后飞斧回收")
	ctx.equal(axe_pool.active_chop_count(), 0, "重劈刀光结束后回收")

	fx_host.free()
