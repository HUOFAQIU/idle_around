extends ScenarioCase


func case_name() -> StringName:
	return &"battle_targeting_and_range"


func run(ctx: ScenarioContext) -> void:
	var host := Node.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(host)
	await tree.process_frame

	var units_root := Node.new()
	units_root.name = "UnitsRoot"
	host.add_child(units_root)

	var session := BattleSession.new()
	session.name = "TestTargetingSession"
	session.units_root = units_root
	host.add_child(session)
	await tree.process_frame

	var empty_slots: Array[SoulSlot] = []
	session.start_with_slots(empty_slots, null)
	session.set_manual_time(true)

	var battle := session.battle
	if battle == null or battle.player == null:
		ctx.check(false, "测试会话启动成功")
		session.stop()
		host.queue_free()
		return

	for _i in range(3):
		session.spawn_monster_for_test(&"green_slime_monster")
	ctx.equal(battle.enemies.size(), 3, "生成 3 只测试敌人")
	if battle.enemies.size() < 3:
		session.stop()
		host.queue_free()
		return

	var e0 := battle.enemies[0]
	var e1 := battle.enemies[1]
	var e2 := battle.enemies[2]
	var player := battle.player
	_place_targets(battle, player, e0, e1, e2)

	var range_rule := TargetRule.new()
	range_rule.mode = TargetRule.Mode.ALL
	range_rule.camp = TargetRule.Camp.ENEMY
	range_rule.ring_mask = NineRings.mask_from_range(1, 2)
	var batches := range_rule.resolve(player.asc, battle)
	var in_range_units: Array = batches[0] if not batches.is_empty() else []
	ctx.check(in_range_units.has(e0) and in_range_units.has(e2), "九环使用范围命中近一~近二内目标")
	ctx.check(not in_range_units.has(e1), "九环使用范围过滤掉中一环目标")

	var combo_rule := TargetRule.new()
	combo_rule.mode = TargetRule.Mode.ALL
	combo_rule.camp = TargetRule.Camp.ENEMY
	combo_rule.ring_mask = (1 << 0) | (1 << 3)
	var combo_batches := combo_rule.resolve(player.asc, battle)
	var combo_units: Array = combo_batches[0] if not combo_batches.is_empty() else []
	ctx.check(combo_units.has(e0) and combo_units.has(e1) and not combo_units.has(e2), "九环组合掩码支持非连续环带筛选")

	_check_lowest_hp(ctx, battle, player, e1)

	_check_range_tooltip(ctx)

	session.stop()
	host.queue_free()
	await tree.process_frame


func _place_targets(
		battle: BattleManager,
		player: BattleUnit,
		e0: BattleUnit,
		e1: BattleUnit,
		e2: BattleUnit
) -> void:
	player.body_radius = 6.0
	e0.body_radius = 6.0
	e1.body_radius = 6.0
	e2.body_radius = 6.0

	e0.position = Vector2(30.0, 0.0)
	e1.position = Vector2(95.0, 0.0)
	e2.position = Vector2(-56.0, 0.0)
	battle.spatial.update(e0)
	battle.spatial.update(e1)
	battle.spatial.update(e2)


func _check_lowest_hp(
		ctx: ScenarioContext,
		battle: BattleManager,
		player: BattleUnit,
		e1: BattleUnit
) -> void:
	var low_rule := TargetRule.new()
	low_rule.mode = TargetRule.Mode.LOWEST_HP_PERCENT
	low_rule.count = 1
	low_rule.camp = TargetRule.Camp.ENEMY
	low_rule.ring_mask = 0

	e1.health_attr.base_value = e1.max_health * 0.4
	e1.health_attr.current_value = e1.max_health * 0.4
	var low_batches := low_rule.resolve(player.asc, battle)
	var picked_low: BattleUnit = (
			low_batches[0][0]
			if not low_batches.is_empty() and not (low_batches[0] as Array).is_empty()
			else null
	)
	ctx.equal(picked_low, e1, "LOWEST_HP_PERCENT 优先命中血量百分比最低的目标")

	e1.health_attr.base_value = e1.max_health
	e1.health_attr.current_value = e1.max_health
	var seen_ids: Dictionary = {}
	for _trial in range(24):
		var tie_batches := low_rule.resolve(player.asc, battle)
		if not tie_batches.is_empty() and not (tie_batches[0] as Array).is_empty():
			var picked: BattleUnit = tie_batches[0][0]
			seen_ids[picked.get_instance_id()] = true
	ctx.check(seen_ids.size() >= 2, "同血量百分比候选目标通过随机打散而非固定锁定首只")


func _check_range_tooltip(ctx: ScenarioContext) -> void:
	var tip_soul := SoulData.new()
	tip_soul.item_name = "范围提示测试"
	tip_soul.tags = [&"Soul.tags.Small"]
	tip_soul.use_rings = 0
	var tip_plain := SoulTooltip.build(tip_soul, TooltipText.Format.PLAIN)
	ctx.check(tip_plain.contains("使用范围：无限"), "未配置环带时 Tooltip 显示使用范围：无限")
	ctx.check(not tip_plain.contains("暴击率"), "暴击率为 0 时 Tooltip 不显示暴击率行")

	tip_soul.use_rings = NineRings.NEAR_RINGS_MASK
	tip_soul.base_attributes = {SoulAttrKeys.CRIT_CHANCE: 25.0}
	var tip_crit := SoulTooltip.build(tip_soul, TooltipText.Format.PLAIN)
	ctx.check(tip_crit.contains("使用范围：(近一，近三)"), "配置近环时 Tooltip 显示使用范围：(近一，近三)")
	ctx.check(tip_crit.contains("暴击率：25 %"), "暴击率大于 0 时 Tooltip 显示暴击率：25 %")
