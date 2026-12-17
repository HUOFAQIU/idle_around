extends ScenarioCase


func case_name() -> StringName:
	return &"battle_unified_runtime"


func run(ctx: ScenarioContext) -> void:
	var host := Node.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(host)
	await tree.process_frame

	var units_root := Node.new()
	units_root.name = "UnitsRoot"
	host.add_child(units_root)

	var session := BattleSession.new()
	session.name = "TestUnifiedRuntimeSession"
	session.units_root = units_root
	host.add_child(session)
	await tree.process_frame

	var slots := _make_test_slots()
	session.start_with_slots(slots, null)
	session.set_manual_time(true)

	var battle := session.battle
	ctx.check(battle != null and battle.player != null, "统一运行时测试会话创建成功")
	if battle == null or battle.player == null:
		session.stop()
		host.queue_free()
		return

	var player := battle.player
	var drill_rt := player.runtime_for_source_index(0)
	ctx.check(drill_rt != null, "电钻 SoulRuntime 已创建")
	if drill_rt == null:
		session.stop()
		host.queue_free()
		return

	ctx.check(
			is_equal_approx(drill_rt.attributes.get_value(SoulAttrKeys.DAMAGE), 100.0),
			"开战光环求值：电钻伤害应为 50+50=100，实际=%.1f" % drill_rt.attributes.get_value(SoulAttrKeys.DAMAGE)
	)
	ctx.check(
			is_equal_approx(drill_rt.attributes.get_value(SoulAttrKeys.POISON), 10.0),
			"开战光环求值：电钻派生剧毒应为 floor(100*0.1)=10，实际=%.1f" % drill_rt.attributes.get_value(SoulAttrKeys.POISON)
	)

	var slow_applied := drill_rt.ability.apply_slow(3.0)
	ctx.check(not slow_applied and is_zero_approx(drill_rt.ability.slow_seconds()), "SLOW_RESIST=100 应完全免疫减速")

	session.spawn_monster_for_test(&"slime_king_monster")
	var enemy: BattleUnit = battle.enemies[0]
	var initial_hp := enemy.asc.get_attribute("health").current_value
	enemy.position = player.position + Vector2(30.0, 0.0)
	battle.spatial.update(enemy)

	session.step_ticks(battle.ticks_for_seconds(1.1))
	await tree.process_frame

	_check_growth(ctx, enemy, initial_hp, drill_rt)

	session.stop()
	host.queue_free()
	await tree.process_frame


func _make_test_slots() -> Array[SoulSlot]:
	var vessel := SoulVesselData.new()
	vessel.item_name = "测试光环魂器"
	vessel.stat_bonuses = {SoulAttrKeys.DAMAGE: 50.0}

	var drill := DrillRuntimeSoul.new()
	var booster := BoosterRuntimeSoul.new()

	var slot0 := SoulSlot.new()
	slot0.soul = drill
	slot0.vessel = vessel
	slot0.container_name = "vessel_test"
	slot0.column = 0
	slot0.width = 1

	var slot1 := SoulSlot.new()
	slot1.soul = booster
	slot1.vessel = vessel
	slot1.container_name = "vessel_test"
	slot1.column = 1
	slot1.width = 1

	var slots: Array[SoulSlot] = [slot0, slot1]
	return slots


func _check_growth(
		ctx: ScenarioContext,
		enemy: BattleUnit,
		initial_hp: float,
		drill_rt: SoulRuntime
) -> void:
	var enemy_hp := enemy.asc.get_attribute("health").current_value
	var enemy_poison := enemy.asc.get_attribute("poison").current_value

	ctx.check(
			is_equal_approx(drill_rt.attributes.get_value(SoulAttrKeys.DAMAGE), 200.0),
			"左邻使用触发局内成长后，电钻伤害应涨至 200，实际=%.1f" % drill_rt.attributes.get_value(SoulAttrKeys.DAMAGE)
	)
	ctx.check(
			is_equal_approx(drill_rt.attributes.get_value(SoulAttrKeys.POISON), 20.0),
			"局内成长后动态光环重算，电钻剧毒应同步涨至 20，实际=%.1f" % drill_rt.attributes.get_value(SoulAttrKeys.POISON)
	)
	ctx.check(
			enemy_hp < initial_hp,
			"电钻主动释放应命中靶怪造成伤害（剩余生命=%.1f）" % enemy_hp
	)
	ctx.check(
			enemy_poison >= 10.0,
			"电钻主动释放应施加派生剧毒（剧毒=%.1f）" % enemy_poison
	)


class DrillRuntimeSoul:
	extends SoulData

	func _configure() -> void:
		item_name = "测试电钻"
		content_id = &"test_drill"
		set_size(Size.SMALL)
		set_types([&"Tool"])
		base_attributes = {
			SoulAttrKeys.COOLDOWN_MAX: 1.0,
			SoulAttrKeys.DAMAGE: 50.0,
			SoulAttrKeys.SLOW_RESIST: 100.0,
		}

	func compute_derived(ctx: SoulAuraCtx) -> void:
		var pre := ctx.self_pre_derived(SoulAttrKeys.DAMAGE)
		ctx.add_derived(SoulAttrKeys.POISON, floorf(pre * 0.1))

	func on_use(ctx: SoulCombatCtx) -> void:
		var target := ctx.nearest_enemy()
		ctx.deal_damage(target, ctx.attr(SoulAttrKeys.DAMAGE))
		ctx.apply_poison(target, ctx.attr(SoulAttrKeys.POISON))


class BoosterRuntimeSoul:
	extends SoulData

	func _configure() -> void:
		item_name = "测试增幅器"
		content_id = &"test_booster"
		set_size(Size.SMALL)

	func event_hooks() -> Array[Dictionary]:
		return [{
			"name": "左邻成长",
			"events": [SoulEvents.SOUL_USED],
			"handler": _on_soul_used,
		},]

	func _on_soul_used(ctx: SoulCombatCtx) -> void:
		var used: Variant = ctx.event_payload.get("used_runtime", null)
		var left := ctx.left_soul()
		if used != null and used == left:
			ctx.add_soul_attr(left, SoulAttrKeys.DAMAGE, 100.0)
