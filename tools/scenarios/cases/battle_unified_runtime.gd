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

	var vessel := SoulVesselData.new()
	vessel.item_name = "测试光环魂器"
	var lamp_aura := SoulAura.new()
	lamp_aura.target_attr = SoulAttrKeys.DAMAGE
	lamp_aura.op = SoulAura.Op.ADD
	lamp_aura.value = 50.0
	var v_auras: Array[SoulAura] = [lamp_aura]
	vessel.vessel_auras = v_auras

	var enchant_shield := SoulAction.new()
	enchant_shield.verb = SoulAction.Verb.GAIN_SHIELD
	enchant_shield.flat_amount = 15.0
	enchant_shield.unit_target_mode = SoulAction.UnitTargetMode.SELF
	var enchant_ab := SoulAbility.new()
	enchant_ab.ability_name = "魂器护盾附魔"
	var ench_triggers: Array[StringName] = [
		GameplayTags.Event_Combat_DamageDealt,
		GameplayTags.Event_Combat_ShieldGained,
	]
	enchant_ab.triggers = ench_triggers
	enchant_ab.once_per_battle = true
	var ench_actions: Array[SoulAction] = [enchant_shield]
	enchant_ab.actions = ench_actions
	var granted: Array[SoulAbility] = [enchant_ab]
	vessel.granted_abilities = granted

	var drill_dmg := SoulAction.new()
	drill_dmg.verb = SoulAction.Verb.DEAL_DAMAGE
	drill_dmg.amount_attr = SoulAttrKeys.DAMAGE
	drill_dmg.unit_target_mode = SoulAction.UnitTargetMode.NEAREST_ENEMY
	drill_dmg.max_range = 200.0

	var drill_poison := SoulAction.new()
	drill_poison.verb = SoulAction.Verb.APPLY_POISON
	drill_poison.amount_attr = SoulAttrKeys.POISON
	drill_poison.unit_target_mode = SoulAction.UnitTargetMode.NEAREST_ENEMY
	drill_poison.max_range = 200.0

	var drill_use := SoulAbility.new()
	drill_use.ability_name = "电钻突刺"
	var use_triggers: Array[StringName] = [SoulAbility.TRIGGER_ON_USE]
	drill_use.triggers = use_triggers
	var use_actions: Array[SoulAction] = [drill_dmg, drill_poison]
	drill_use.actions = use_actions

	var drill_derived_poison := SoulAura.new()
	drill_derived_poison.target_attr = SoulAttrKeys.POISON
	drill_derived_poison.op = SoulAura.Op.DERIVED
	drill_derived_poison.derived_source = SoulAura.DerivedSource.SELF_ATTR
	drill_derived_poison.source_attr = SoulAttrKeys.DAMAGE
	drill_derived_poison.value = 0.1
	drill_derived_poison.round_mode = SoulAura.RoundMode.FLOOR

	var drill := SoulData.new()
	drill.item_name = "测试电钻"
	drill.content_id = "test_drill"
	drill.category = "SOUL"
	var drill_types: Array[StringName] = [&"Soul.types.Tool"]
	drill.types = drill_types
	drill.base_attributes = {
		SoulAttrKeys.COOLDOWN_MAX: 1.0,
		SoulAttrKeys.DAMAGE: 50.0,
		SoulAttrKeys.SLOW_RESIST: 100.0,
	}
	var drill_abilities: Array[SoulAbility] = [drill_use]
	drill.abilities = drill_abilities
	var drill_auras: Array[SoulAura] = [drill_derived_poison]
	drill.auras = drill_auras

	var left_filter := SoulFilter.new()
	left_filter.position_scope = SoulFilter.PositionScope.LEFT
	var grow_action := SoulAction.new()
	grow_action.verb = SoulAction.Verb.MODIFY_SOUL_ATTR
	grow_action.target_attr_key = SoulAttrKeys.DAMAGE
	grow_action.flat_amount = 100.0
	grow_action.soul_filter = left_filter
	var grow_ab := SoulAbility.new()
	grow_ab.ability_name = "左邻成长"
	var grow_triggers: Array[StringName] = [GameplayTags.Event_Combat_SoulUsed]
	grow_ab.triggers = grow_triggers
	grow_ab.trigger_filter = left_filter
	var grow_actions: Array[SoulAction] = [grow_action]
	grow_ab.actions = grow_actions

	var booster := SoulData.new()
	booster.item_name = "测试增幅器"
	booster.content_id = "test_booster"
	booster.category = "SOUL"
	var booster_abilities: Array[SoulAbility] = [grow_ab]
	booster.abilities = booster_abilities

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
	session.start(slots, null)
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

	var enemy_hp := enemy.asc.get_attribute("health").current_value
	var enemy_poison := enemy.asc.get_attribute("poison").current_value
	var player_shield := player.asc.get_attribute("shield").current_value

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
	ctx.check(
		is_equal_approx(player_shield, 30.0),
		"魂器附魔赋予容器内 2 颗魂灵各触发 1 次（once_per_battle + 多触发器 OR），合计应得 30 护盾，实际=%.1f" % player_shield
	)
	var ench_runs: Array[int] = []
	for rt in player.loadout:
		for runner in rt.ability_runners:
			if runner.definition == enchant_ab and runner.trigger_event_tag == GameplayTags.Event_Combat_DamageDealt:
				ench_runs.append(runner.run_count())
	ctx.check(
		ench_runs == [1, 1],
		"容器内 2 颗魂灵的附魔能力应各自严格执行 1 次（防 ShieldGained 递归），实际=%s" % str(ench_runs)
	)

	session.stop()
	host.queue_free()
	await tree.process_frame
