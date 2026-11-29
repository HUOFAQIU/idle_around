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

	var shield_eff := GameplayEffect.new()
	var shield_exec := ShieldExecution.new()
	shield_exec.base_shield = 15.0
	var sh_execs: Array[GameplayExecutionCalculation] = [shield_exec]
	shield_eff.executions = sh_execs

	var dmg_eff := GameplayEffect.new()
	var dmg_exec := SoulDamageExecution.new()
	dmg_exec.base_damage = 100.0
	var d_execs: Array[GameplayExecutionCalculation] = [dmg_exec]
	dmg_eff.executions = d_execs

	var rule := TargetRule.new()
	rule.mode = TargetRule.Mode.LOWEST_HP_PERCENT
	rule.max_range = 100.0
	var unit_step := UnitSkillStep.new()
	unit_step.target_rule = rule
	var step_effects: Array[GameplayEffect] = [dmg_eff]
	unit_step.effects = step_effects

	var haste_rule := SoulTargetRule.new()
	haste_rule.mode = SoulTargetRule.Mode.ALL
	haste_rule.include_self = true
	var haste_step := SoulSkillStep.new()
	haste_step.target_rule = haste_rule
	haste_step.haste_duration = 1.5

	var skill := SkillDefinition.new()
	skill.id = "TestPortSoul"
	skill.cooldown_seconds = 1.0
	var steps: Array[SkillStep] = [unit_step]
	skill.steps = steps

	var trig_dmg := PassiveTrigger.new()
	trig_dmg.event_tag = GameplayTags.Event_Combat_DamageDealt
	trig_dmg.target_scope = PassiveTrigger.TargetScope.SELF
	var t_effects: Array[GameplayEffect] = [shield_eff]
	trig_dmg.effects = t_effects
	var t_steps: Array[SkillStep] = [haste_step]
	trig_dmg.steps = t_steps

	var trig_kill := PassiveTrigger.new()
	trig_kill.event_tag = GameplayTags.Event_Combat_EnemyKilled
	trig_kill.target_scope = PassiveTrigger.TargetScope.SELF
	trig_kill.charge_source_seconds = 0.5

	var trig_shield := PassiveTrigger.new()
	trig_shield.event_tag = GameplayTags.Event_Combat_ShieldGained
	trig_shield.target_scope = PassiveTrigger.TargetScope.SELF
	trig_shield.effects = t_effects

	var soul := SoulData.new()
	soul.item_name = "测试端口魂灵"
	soul.category = "SOUL"
	soul.skill = skill
	var triggers: Array[PassiveTrigger] = [trig_dmg, trig_kill, trig_shield]
	soul.triggers = triggers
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
	var enemy := battle.enemies[0]
	enemy.position = Vector2(20.0, 0.0)
	battle.spatial.update(enemy)

	session.step_ticks(90)
	await tree.process_frame

	var player := battle.player
	ctx.check(enemy.is_dead, "测试魂灵击杀测试敌人")
	ctx.check(player.shield_attr.current_value >= 15.0, "DamageDealt 触发器成功为玩家叠加护盾")

	var dmg_runs := 0
	var kill_runs := 0
	var shield_runs := 0
	for child in player.asc.get_children():
		if child is SoulTriggerAbility:
			var trig := child as SoulTriggerAbility
			if trig.definition == trig_dmg:
				dmg_runs = trig.run_count
			elif trig.definition == trig_kill:
				kill_runs = trig.run_count
			elif trig.definition == trig_shield:
				shield_runs = trig.run_count

	ctx.check(dmg_runs >= 1, "Event.Combat.DamageDealt 触发器成功响应")
	ctx.check(kill_runs >= 1, "Event.Combat.EnemyKilled 触发器成功响应")
	ctx.equal(shield_runs, 1, "ShieldGained 触发器在同链内被防重入保护截断为 1 次不死循环")

	var main_ability: ChargedAbility = player.loadout[0].ability
	ctx.check(main_ability.haste_seconds() > 0.0, "PassiveTrigger.steps 成功执行 SoulSkillStep 施加加速")

	session.stop()
	host.queue_free()
	await tree.process_frame
