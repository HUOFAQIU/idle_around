extends ScenarioCase


func case_name() -> StringName:
	return &"battle_damage_numbers"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	var pool := BattleDamageNumbers.new()
	var expected := {
		BattleDamageNumbers.Kind.NORMAL: GameColors.DAMAGE,
		BattleDamageNumbers.Kind.CRIT: GameColors.CRIT,
		BattleDamageNumbers.Kind.BURN: GameColors.BURN,
		BattleDamageNumbers.Kind.POISON: GameColors.POISON,
		BattleDamageNumbers.Kind.HEAL: GameColors.HEAL,
		BattleDamageNumbers.Kind.SHIELD: GameColors.SHIELD,
	}
	for kind in expected:
		ctx.equal(BattleDamageNumbers.KIND_COLORS[kind], expected[kind], "飘字颜色应与战斗语义色一致 %d" % kind)

	var s0 := pool.spawn(Vector3.ZERO, 42.0, BattleDamageNumbers.Kind.NORMAL, 101)
	ctx.check(s0 >= 0 and pool.active_count() == 1, "普通伤害数字成功入池")
	ctx.equal(pool.amount_at(s0), 42, "普通伤害数值准确写入")

	var b1 := pool.spawn(Vector3(1.0, 0.5, 0.0), 8.0, BattleDamageNumbers.Kind.BURN, 202)
	pool.step(0.05)
	var b2 := pool.spawn(Vector3(1.0, 0.5, 0.0), 12.0, BattleDamageNumbers.Kind.BURN, 202)
	ctx.equal(b1, b2, "同单位 0.18s 内灼烧应合并到同一槽位")
	ctx.equal(pool.amount_at(b1), 20, "合并后的灼烧数值应累加为 20")
	ctx.equal(pool.active_count(), 2, "合并后活跃数量保持为 2")

	var crit_slot := pool.spawn(Vector3(2.0, 1.0, 0.0), 150.0, BattleDamageNumbers.Kind.CRIT, 303)
	ctx.check(crit_slot >= 0 and pool.amount_at(crit_slot) == 150, "暴击数字不受低优先级节流限制")

	pool.step(1.2)
	ctx.equal(pool.active_count(), 0, "超过生命周期后所有数字应自动回收归零")

	for i in 30:
		pool.spawn(Vector3(float(i), 0.0, 0.0), 10.0, BattleDamageNumbers.Kind.NORMAL, 1000 + i)
	ctx.check(
			pool.active_count() <= BattleDamageNumbers.MAX_SPAWN_PER_FRAME,
			"单帧普通伤害生成数应受每帧预算节流（实际=%d）" % pool.active_count()
	)
