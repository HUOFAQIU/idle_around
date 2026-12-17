extends ScenarioCase

const BingChaJiScript = preload("res://base_mods/core/souls/bing_cha_ji/bing_cha_ji_soul.gd")


func case_name() -> StringName:
	return &"battle_bing_cha_ji"


func run(ctx: ScenarioContext) -> void:
	var template := ContentDB.get_soul(&"bing_cha_ji_soul")
	ctx.check(template != null, "已加载 bing_cha_ji_soul")
	if template == null:
		return

	_test_stepped_freeze_and_tooltip(ctx, template)
	await _test_line_attack_and_freeze_stack_trigger(ctx, template)


func _test_stepped_freeze_and_tooltip(ctx: ScenarioContext, template: SoulData) -> void:
	var cases := [
		{"pct": 0, "expected": 10},
		{"pct": 19, "expected": 10},
		{"pct": 20, "expected": 9},
		{"pct": 40, "expected": 8},
		{"pct": 60, "expected": 7},
		{"pct": 80, "expected": 6},
		{"pct": 99, "expected": 6},
		{"pct": 100, "expected": 5},
	]
	for item in cases:
		var inst := template.make_instance() as SoulData
		inst.emotions = {&"freeze": int(item["pct"])}
		var attrs := SoulAttributes.new()
		attrs.seed_from_soul(inst, inst.base_attributes)
		ctx.equal(
				attrs.get_int(SoulAttrKeys.FREEZE),
				int(item["expected"]),
				"冰叉戟 freeze %d%% 应为阶梯整数 %d" % [int(item["pct"]), int(item["expected"])]
		)

	var max_inst := template.make_instance() as SoulData
	max_inst.emotions = {&"cooldown": 100, &"freeze": 100, &"damage": 0}
	var max_tip := SoulTooltip.build(max_inst, TooltipText.Format.PLAIN)
	var expected_freeze := TooltipText.format_number(BingChaJiScript.FREEZE_DURATION)
	ctx.check(max_tip.contains("(近一，中一)"), "冰叉戟 Tooltip 显示范围 (近一，中一)")
	ctx.check(max_tip.contains("累计 5 次"), "冰叉戟 100% 冻结情绪 Tooltip 显示累计 5 次")
	ctx.check(
			max_tip.contains("冻结命中的第一个敌人 %s 秒" % expected_freeze),
			"冰叉戟 Tooltip 应动态显示冻结时长 %s 秒" % expected_freeze
	)
	ctx.check(
			not max_tip.contains("{") and not max_tip.contains("}"),
			"冰叉戟 Tooltip 不应残留未替换占位符"
	)

	var min_inst := template.make_instance() as SoulData
	min_inst.emotions = {&"cooldown": 0, &"freeze": 0, &"damage": 0}
	var min_tip := SoulTooltip.build(min_inst, TooltipText.Format.PLAIN)
	ctx.check(min_tip.contains("累计 10 次"), "冰叉戟 0% 冻结情绪 Tooltip 显示累计 10 次")


func _test_line_attack_and_freeze_stack_trigger(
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
	session.name = "TestBingChaJiSession"
	session.units_root = units_root
	host.add_child(session)
	await tree.process_frame

	var soul := template.make_instance() as SoulData
	soul.emotions = {&"cooldown": 100, &"freeze": 100, &"damage": 0}
	var slots := SoulSlot.virtual_slots([soul])

	session.start_with_slots(slots, null)
	session.set_manual_time(true)

	var battle := session.battle
	if battle == null or battle.player == null:
		ctx.check(false, "冰叉戟测试战斗会话启动成功")
		session.stop()
		host.queue_free()
		return

	var player := battle.player
	player.position = Vector2.ZERO
	player.body_radius = 6.0

	for _i in range(4):
		session.spawn_monster_for_test(&"green_slime_monster")
	if battle.enemies.size() < 4:
		ctx.check(false, "生成 4 只测试敌人")
		session.stop()
		host.queue_free()
		return

	_prepare_enemies(battle)

	var e1 := battle.enemies[0]
	var e2 := battle.enemies[1]
	var e3 := battle.enemies[2]
	var e4 := battle.enemies[3]

	e1.position = Vector2(45.0, 0.0)
	e2.position = Vector2(85.0, 0.0)
	e3.position = Vector2(50.0, 75.0)
	e4.position = Vector2(150.0, 0.0)
	for enemy in battle.enemies:
		battle.spatial.update(enemy)

	session.step_ticks(battle.ticks_for_seconds(1.2))

	_check_line_hits(ctx, e1, e2, e3, e4)

	var rt := player.loadout[0]
	_check_free_cast(ctx, player, rt, e1)

	e1.position = Vector2(200.0, 0.0)
	e2.position = Vector2(210.0, 0.0)
	e3.position = Vector2(220.0, 0.0)
	e4.position = Vector2(230.0, 0.0)
	for enemy in battle.enemies:
		battle.spatial.update(enemy)

	_check_empty_cast(ctx, player, rt, e4)

	session.stop()
	host.queue_free()
	await tree.process_frame


func _prepare_enemies(battle: BattleManager) -> void:
	for enemy in battle.enemies:
		enemy.body_radius = 6.0
		enemy.max_health = 500.0
		enemy.health_attr.base_value = 500.0
		enemy.health_attr.current_value = 500.0


func _check_line_hits(
		ctx: ScenarioContext,
		e1: BattleUnit,
		e2: BattleUnit,
		e3: BattleUnit,
		e4: BattleUnit
) -> void:
	ctx.check(e1.health_attr.current_value < 500.0, "直线上首个敌人受到伤害")
	ctx.check(e2.health_attr.current_value < 500.0, "直线上第二个敌人同样受到伤害")
	ctx.near(e3.health_attr.current_value, 500.0, 0.01, "偏离直线的敌人不受伤害")
	ctx.near(e4.health_attr.current_value, 500.0, 0.01, "超出使用范围的直线上敌人不受伤害")
	ctx.check(
			e1.asc != null and e1.asc.has_tag(GameplayTags.State_Frozen),
			"直线上第一个敌人被冻结"
	)
	ctx.check(
			e2.asc != null and not e2.asc.has_tag(GameplayTags.State_Frozen),
			"直线上第二个敌人不被冻结"
	)


func _check_free_cast(
		ctx: ScenarioContext,
		player: BattleUnit,
		rt: SoulRuntime,
		e1: BattleUnit
) -> void:
	var ability := rt.ability as AutoCastAbility
	ctx.equal(int(rt.counters.get("activations", 0)), 1, "1.2 秒内触发 1 次主动释放")
	var accum_after_cast := int(rt.counters.get("freeze_accum", 0))
	ctx.equal(accum_after_cast, 1, "自身冻结同样计入冻结累计")

	var acts_before := int(rt.counters.get("activations", 0))
	var ratio_before := ability.charge_ratio()
	var e1_hp_before := e1.health_attr.current_value
	var needed := 5 - accum_after_cast
	for i in range(needed):
		UnitTriggerDispatcher.notify_freeze_applied(
				player, e1, CombatTrace.new("test_freeze_hit_%d" % i)
		)

	ctx.equal(
			int(rt.counters.get("activations", 0)),
			acts_before + 1,
			"累计 5 次冻结时立即免费使用冰叉戟"
	)
	ctx.equal(int(rt.counters.get("freeze_accum", 0)), 0, "触发后扣除累计次数并清零余数")
	ctx.check(e1.health_attr.current_value < e1_hp_before, "免费释放再次命中范围内直线敌人")
	ctx.check(ability.charge_ratio() >= ratio_before - 0.001, "被动触发免费使用不重置冷却条")


func _check_empty_cast(
		ctx: ScenarioContext,
		player: BattleUnit,
		rt: SoulRuntime,
		e4: BattleUnit
) -> void:
	var acts_empty_before := int(rt.counters.get("activations", 0))
	var empty_casts_before := int(rt.counters.get("empty_casts", 0))
	for i in range(5):
		UnitTriggerDispatcher.notify_freeze_applied(
				player, e4, CombatTrace.new("test_freeze_empty_%d" % i)
		)

	ctx.equal(
			int(rt.counters.get("activations", 0)),
			acts_empty_before + 1,
			"范围内无敌人时累计满 5 次仍照常触发释放"
	)
	ctx.equal(
			int(rt.counters.get("empty_casts", 0)),
			empty_casts_before + 1,
			"无敌人触发计为空放且不丢弃累计"
	)
	ctx.equal(int(rt.counters.get("freeze_accum", 0)), 0, "无敌人触发后同样扣除 5 次累计")
