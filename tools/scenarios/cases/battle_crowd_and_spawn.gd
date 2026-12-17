extends ScenarioCase


func case_name() -> StringName:
	return &"battle_crowd_and_spawn"


func run(ctx: ScenarioContext) -> void:
	var host := Node.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(host)
	await tree.process_frame

	var units_root := Node.new()
	units_root.name = "UnitsRoot"
	host.add_child(units_root)

	var session := BattleSession.new()
	session.name = "TestCrowdSession"
	session.units_root = units_root
	host.add_child(session)
	await tree.process_frame

	var profile := GameFlow.get_player_profile()
	var empty_slots: Array[SoulSlot] = []
	session.start_with_slots(empty_slots, null)
	session.set_manual_time(true)

	var battle := session.battle
	ctx.check(battle != null and battle.player != null, "空地图会话与玩家创建成功")
	if battle == null or battle.player == null:
		session.stop()
		host.queue_free()
		return

	ctx.equal(battle.player.body_radius, profile.body_radius, "玩家 body_radius 从 PlayerProfile 读取")

	var king_ok := session.spawn_monster_for_test(&"slime_king_monster")
	var slime_ok := session.spawn_monster_for_test(&"green_slime_monster")
	ctx.check(king_ok and slime_ok, "成功生成史莱姆王与绿史莱姆")
	if not (king_ok and slime_ok) or battle.enemies.size() < 2:
		session.stop()
		host.queue_free()
		return

	var king := battle.enemies[0]
	var small := battle.enemies[1]
	king.position = Vector2(90.0, 0.0)
	battle.spatial.update(king)
	small.position = Vector2(72.0, 4.0)
	battle.spatial.update(small)

	var clear_pos := battle.spatial.find_clear_spawn_pos(
			Vector2.ZERO,
			Vector2(96.0, 128.0),
			small.body_radius,
			battle.rng,
			8
	)
	var clear_dist := clear_pos.length()
	ctx.check(clear_dist >= 95.5 and clear_dist <= 128.5, "刷怪落点落在连续环带内")
	ctx.check(
			clear_pos.distance_to(king.position) >= king.body_radius + small.body_radius - 1.0,
			"刷怪落点避开已有巨型单位占位"
	)

	var king_x_before := king.position.x
	var init_pair_dist := king.position.distance_to(small.position)
	session.step_ticks(40)
	var after_pair_dist := king.position.distance_to(small.position)

	ctx.check(after_pair_dist > init_pair_dist + 2.0, "重叠的小怪与史莱姆王通过 PBD 分离拉开间距")
	ctx.check(king.position.x <= king_x_before + 0.5, "小怪不会将史莱姆王反向顶退")

	session.stop()
	host.queue_free()
	await tree.process_frame
