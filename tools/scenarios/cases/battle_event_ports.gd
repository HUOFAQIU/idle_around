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

	var soul := PortTestSoul.new()
	var slots := SoulSlot.virtual_slots([soul])

	session.start_with_slots(slots, null)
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

	var dmg_runs: int = 0
	var kill_runs: int = 0
	var shield_runs: int = 0
	for runner in player.soul_loadout.event_runners:
		if runner.trigger_event_tag == SoulEvents.DAMAGE_DEALT:
			dmg_runs = runner.run_count()
		elif runner.trigger_event_tag == SoulEvents.ENEMY_KILLED:
			kill_runs = runner.run_count()
		elif runner.trigger_event_tag == SoulEvents.SHIELD_GAINED:
			shield_runs = runner.run_count()

	ctx.check(dmg_runs >= 1, "Event.Combat.DamageDealt 能力成功响应")
	ctx.check(kill_runs >= 1, "Event.Combat.EnemyKilled 能力成功响应")
	ctx.equal(shield_runs, 1, "ShieldGained 能力在同链内被防重入保护截断为 1 次不死循环")

	var main_ability: ChargedAbility = player.loadout[0].ability
	ctx.check(main_ability.haste_seconds() > 0.0, "SoulCombatCtx.haste_souls 成功施加魂灵加速")

	session.stop()
	host.queue_free()
	await tree.process_frame


class PortTestSoul:
	extends SoulData

	func _configure() -> void:
		item_name = "测试端口魂灵"
		content_id = &"test_port_soul"
		set_size(Size.SMALL)
		base_attributes = {
			SoulAttrKeys.COOLDOWN_MAX: 1.0,
			SoulAttrKeys.DAMAGE: 100.0,
		}

	func on_use(ctx: SoulCombatCtx) -> void:
		ctx.deal_damage(ctx.lowest_hp_enemy(), ctx.attr(SoulAttrKeys.DAMAGE))

	func event_hooks() -> Array[Dictionary]:
		return [
			{
				"name": "造伤触发",
				"events": [SoulEvents.DAMAGE_DEALT],
				"handler": _on_damage_dealt,
			},
			{
				"name": "击杀充能",
				"events": [SoulEvents.ENEMY_KILLED],
				"handler": _on_enemy_killed,
			},
			{
				"name": "护盾递归测试",
				"events": [SoulEvents.SHIELD_GAINED],
				"handler": _on_shield_gained,
			},
		]

	func _on_damage_dealt(ctx: SoulCombatCtx) -> void:
		ctx.gain_shield(ctx.self_unit(), 15.0)
		ctx.haste_souls(ctx.self_soul(), 1.5)

	func _on_enemy_killed(ctx: SoulCombatCtx) -> void:
		ctx.charge_souls(ctx.self_soul(), 0.5)

	func _on_shield_gained(ctx: SoulCombatCtx) -> void:
		ctx.gain_shield(ctx.self_unit(), 15.0)
