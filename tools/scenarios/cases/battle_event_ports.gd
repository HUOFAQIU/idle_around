extends ScenarioCase


func case_name() -> StringName:
	return &"battle_event_ports"


func run(ctx: ScenarioContext) -> void:
	var host := Node.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(host)
	await tree.process_frame

	var units_root := Node.new()
	units_root.name = "UnitsRoot"
	host.add_child(units_root)

	var session := BattleSession.new()
	session.name = "TestEventPortsSession"
	session.units_root = units_root
	host.add_child(session)
	await tree.process_frame

	var dmg_act := SoulAction.new()
	dmg_act.verb = SoulAction.Verb.DEAL_DAMAGE
	dmg_act.amount_attr = SoulAttrKeys.DAMAGE
	dmg_act.unit_target_mode = SoulAction.UnitTargetMode.LOWEST_HP_ENEMY
	dmg_act.max_range = 100.0
	var active_ab := SoulAbility.new()
	active_ab.ability_name = "端口攻击"
	var active_triggers: Array[StringName] = [SoulAbility.TRIGGER_ON_USE]
	active_ab.triggers = active_triggers
	var active_actions: Array[SoulAction] = [dmg_act]
	active_ab.actions = active_actions

	var shield_act := SoulAction.new()
	shield_act.verb = SoulAction.Verb.GAIN_SHIELD
	shield_act.flat_amount = 15.0
	shield_act.unit_target_mode = SoulAction.UnitTargetMode.SELF

	var self_filter := SoulFilter.new()
	self_filter.position_scope = SoulFilter.PositionScope.SELF
	var haste_act := SoulAction.new()
	haste_act.verb = SoulAction.Verb.HASTE_SOUL
	haste_act.flat_amount = 1.5
	haste_act.soul_filter = self_filter

	var ab_dmg := SoulAbility.new()
	ab_dmg.ability_name = "造伤触发"
	var dmg_triggers: Array[StringName] = [GameplayTags.Event_Combat_DamageDealt]
	ab_dmg.triggers = dmg_triggers
	var dmg_actions: Array[SoulAction] = [shield_act, haste_act]
	ab_dmg.actions = dmg_actions

	var charge_act := SoulAction.new()
	charge_act.verb = SoulAction.Verb.CHARGE_SOUL
	charge_act.flat_amount = 0.5
	charge_act.soul_filter = self_filter
	var ab_kill := SoulAbility.new()
	ab_kill.ability_name = "击杀充能"
	var kill_triggers: Array[StringName] = [GameplayTags.Event_Combat_EnemyKilled]
	ab_kill.triggers = kill_triggers
	var kill_actions: Array[SoulAction] = [charge_act]
	ab_kill.actions = kill_actions

	var ab_shield := SoulAbility.new()
	ab_shield.ability_name = "护盾递归测试"
	var shield_triggers: Array[StringName] = [GameplayTags.Event_Combat_ShieldGained]
	ab_shield.triggers = shield_triggers
	var shield_actions: Array[SoulAction] = [shield_act]
	ab_shield.actions = shield_actions

	var soul := SoulData.new()
	soul.item_name = "测试端口魂灵"
	soul.content_id = &"test_port_soul"
	soul.category = "SOUL"
	soul.base_attributes = {
		SoulAttrKeys.COOLDOWN_MAX: 1.0,
		SoulAttrKeys.DAMAGE: 100.0,
	}
	var abilities: Array[SoulAbility] = [active_ab, ab_dmg, ab_kill, ab_shield]
	soul.abilities = abilities
	var slots := SoulSlot.virtual_slots([soul])

	session.start(slots, null)
	session.set_manual_time(true)

	var battle := session.battle
	ctx.check(battle != null and battle.player != null, "事件端口测试会话创建成功")
	if battle == null or battle.player == null:
		session.stop()
		host.queue_free()
		return

	session.spawn_monster_for_test(&"green_slime_monster")
	var enemy: BattleUnit = battle.enemies[0]
	enemy.position = Vector2(20.0, 0.0)
	battle.spatial.update(enemy)

	session.step_ticks(90)
	await tree.process_frame

	var player := battle.player
	ctx.check(enemy.is_dead, "测试魂灵击杀测试敌人")
	ctx.check(player.shield_attr.current_value >= 15.0, "DamageDealt 能力成功为玩家叠加护盾")

	var dmg_runs := 0
	var kill_runs := 0
	var shield_runs := 0
	for runner in player.soul_loadout.ability_runners:
		if runner.definition == ab_dmg:
			dmg_runs = runner.run_count()
		elif runner.definition == ab_kill:
			kill_runs = runner.run_count()
		elif runner.definition == ab_shield:
			shield_runs = runner.run_count()

	ctx.check(dmg_runs >= 1, "Event.Combat.DamageDealt 能力成功响应")
	ctx.check(kill_runs >= 1, "Event.Combat.EnemyKilled 能力成功响应")
	ctx.equal(shield_runs, 1, "ShieldGained 能力在同链内被防重入保护截断为 1 次不死循环")

	var main_ability: ChargedAbility = player.loadout[0].ability
	ctx.check(main_ability.haste_seconds() > 0.0, "SoulAction.HASTE_SOUL 成功施加魂灵加速")

	session.stop()
	host.queue_free()
	await tree.process_frame
