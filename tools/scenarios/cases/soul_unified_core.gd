extends ScenarioCase


class MockSoulEntry:
	extends RefCounted

	var soul: SoulData
	var slot: SoulSlot
	var attributes: SoulAttributes
	var auras: Array[SoulAura] = []


func case_name() -> StringName:
	return &"soul_unified_core"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	_test_attributes_three_layers_and_clamps(ctx)
	_test_attributes_emotion_seeding(ctx)
	_test_filter_positions_types_tags_and_logic(ctx)
	_test_board_prereqs_and_ability_helpers(ctx)
	_test_aura_solver_three_stages_and_idempotence(ctx)
	_test_vessel_aura_scoping(ctx)
	_test_preview_for_vessels_preserves_containers(ctx)


func _test_attributes_three_layers_and_clamps(ctx: ScenarioContext) -> void:
	var attrs := SoulAttributes.new()
	attrs.set_base(SoulAttrKeys.DAMAGE, 20.0)
	attrs.set_base(SoulAttrKeys.COOLDOWN_MAX, 1.5)
	attrs.set_base(SoulAttrKeys.MULTICAST, 1.0)
	attrs.set_base(SoulAttrKeys.CRIT_CHANCE, 85.0)

	attrs.add_mod(SoulAttrKeys.DAMAGE, 10.0)
	attrs.add_aura_add(SoulAttrKeys.DAMAGE, 5.0)
	attrs.add_aura_mul(SoulAttrKeys.DAMAGE, 0.2)
	attrs.add_aura_derived(SoulAttrKeys.DAMAGE, 4.0)
	ctx.check(
		is_equal_approx(attrs.get_pre_derived(SoulAttrKeys.DAMAGE), 42.0),
		"ADD+MUL pre_derived 应为 (20+10+5)*1.2=42，实际=%.2f" % attrs.get_pre_derived(SoulAttrKeys.DAMAGE)
	)
	ctx.check(
		is_equal_approx(attrs.get_value(SoulAttrKeys.DAMAGE), 46.0),
		"三层合计应为 42+4=46，实际=%.2f" % attrs.get_value(SoulAttrKeys.DAMAGE)
	)

	attrs.add_aura_add(SoulAttrKeys.COOLDOWN_MAX, -1.0)
	ctx.check(
		is_equal_approx(attrs.get_value(SoulAttrKeys.COOLDOWN_MAX), 1.0),
		"主动冷却下限应锁在 1.0s，实际=%.2f" % attrs.get_value(SoulAttrKeys.COOLDOWN_MAX)
	)

	attrs.add_aura_add(SoulAttrKeys.CRIT_CHANCE, 40.0)
	ctx.check(
		is_equal_approx(attrs.get_value(SoulAttrKeys.CRIT_CHANCE), 100.0),
		"暴击率上限应锁在 100，实际=%.2f" % attrs.get_value(SoulAttrKeys.CRIT_CHANCE)
	)

	attrs.clear_aura()
	ctx.check(
		is_equal_approx(attrs.get_value(SoulAttrKeys.DAMAGE), 30.0),
		"clear_aura 后应保留 Base+Mod=30，实际=%.2f" % attrs.get_value(SoulAttrKeys.DAMAGE)
	)


func _test_attributes_emotion_seeding(ctx: ScenarioContext) -> void:
	var soul := SoulData.new()
	soul.emotion_ranges = {
		SoulEmotion.DAMAGE: Vector2(10.0, 30.0),
		SoulEmotion.COOLDOWN: Vector2(3.0, 5.0),
		SoulEmotion.CAST_TIMES: Vector2(1.0, 3.0),
	}
	soul.emotions = {
		SoulEmotion.DAMAGE: 50,
		SoulEmotion.COOLDOWN: 50,
		SoulEmotion.CAST_TIMES: 100,
	}
	var attrs := SoulAttributes.new()
	attrs.seed_from_soul(soul, {SoulAttrKeys.SHIELD: 25.0})
	ctx.check(
		is_equal_approx(attrs.get_value(SoulAttrKeys.DAMAGE), 20.0),
		"情绪伤害 50%% 应为 20，实际=%.2f" % attrs.get_value(SoulAttrKeys.DAMAGE)
	)
	ctx.check(
		is_equal_approx(attrs.get_value(SoulAttrKeys.COOLDOWN_MAX), 4.0),
		"情绪冷却 50%% 应为 4.0s，实际=%.2f" % attrs.get_value(SoulAttrKeys.COOLDOWN_MAX)
	)
	ctx.check(
		attrs.get_int(SoulAttrKeys.MULTICAST) == 3,
		"情绪多重触发 100%% 应为 3，实际=%d" % attrs.get_int(SoulAttrKeys.MULTICAST)
	)
	ctx.check(
		is_equal_approx(attrs.get_value(SoulAttrKeys.SHIELD), 25.0),
		"未被情绪覆盖的模板基础护盾应保留 25，实际=%.2f" % attrs.get_value(SoulAttrKeys.SHIELD)
	)


func _test_filter_positions_types_tags_and_logic(ctx: ScenarioContext) -> void:
	var left := _make_entry("v1", 0, 1, [&"Soul.types.Wolf"], [&"Soul.tags.Small"], 3.0, 20.0)
	var mid := _make_entry("v1", 1, 2, [&"Soul.types.Tool"], [&"Soul.tags.Medium"], 4.0, 50.0)
	var right := _make_entry("v1", 3, 1, [&"Soul.types.Wolf"], [&"Soul.tags.Small", &"Soul.tags.Burn"], 0.0, 0.0)
	var other_vessel := _make_entry("v2", 0, 1, [&"Soul.types.Wolf"], [&"Soul.tags.Small"], 2.0, 15.0)

	var adj_filter := SoulFilter.new()
	adj_filter.position_scope = SoulFilter.PositionScope.ADJACENT
	ctx.check(adj_filter.matches(left, mid), "左邻魂灵应匹配 ADJACENT")
	ctx.check(adj_filter.matches(right, mid), "右邻魂灵应匹配 ADJACENT")
	ctx.check(not adj_filter.matches(other_vessel, mid), "跨魂器魂灵不应匹配 ADJACENT")

	var active_wolf := SoulFilter.new()
	active_wolf.required_types = [&"Soul.types.Wolf"]
	active_wolf.require_active_cooldown = true
	ctx.check(active_wolf.matches(left, mid), "主动狼魂灵应匹配")
	ctx.check(not active_wolf.matches(right, mid), "被动狼魂灵（cooldown=0）不应匹配主动筛选")

	var or_filter := SoulFilter.new()
	or_filter.logic = SoulFilter.Logic.ANY
	var f_burn := SoulFilter.new()
	f_burn.required_tags = [&"Soul.tags.Burn"]
	var f_high_dmg := SoulFilter.new()
	f_high_dmg.min_attr_key = SoulAttrKeys.DAMAGE
	f_high_dmg.min_attr_value = 40.0
	or_filter.children = [f_burn, f_high_dmg]
	ctx.check(or_filter.matches(right, mid), "OR 过滤器应命中带 Burn 标签的魂灵")
	ctx.check(or_filter.matches(mid, mid), "OR 过滤器应命中高伤害魂灵")
	ctx.check(not or_filter.matches(left, mid), "OR 过滤器不应命中无 Burn 且低伤的魂灵")


func _test_board_prereqs_and_ability_helpers(ctx: ScenarioContext) -> void:
	var w1 := _make_entry("v1", 0, 1, [&"Soul.types.Weapon"], [], 3.0, 20.0)
	var t1 := _make_entry("v1", 1, 1, [&"Soul.types.Tool"], [], 4.0, 10.0)
	var board := [w1, t1]

	var weapon_filter := SoulFilter.new()
	weapon_filter.required_types = [&"Soul.types.Weapon"]
	var solo_weapon := BoardPrereq.new()
	solo_weapon.filter = weapon_filter
	solo_weapon.compare = BoardPrereq.Compare.EXACTLY
	solo_weapon.count = 1

	var ability := SoulAbility.new()
	ability.triggers = [SoulAbility.TRIGGER_ON_USE, GameplayTags.Event_Combat_SlowApplied]
	ability.prereqs = [solo_weapon]
	ctx.check(ability.is_active_use(), "含 TRIGGER_ON_USE 的能力应识别为主动释放")
	ctx.check(ability.listens_to(GameplayTags.Event_Combat_SlowApplied), "应支持多触发器 OR 监听")
	ctx.check(ability.prereqs_met(board, t1), "棋盘恰好 1 把武器时 Prereq 应通过")

	var w2 := _make_entry("v1", 2, 1, [&"Soul.types.Weapon"], [], 3.0, 25.0)
	ctx.check(not ability.prereqs_met([w1, t1, w2], t1), "棋盘有 2 把武器时 EXACTLY 1 应失败")


func _test_aura_solver_three_stages_and_idempotence(ctx: ScenarioContext) -> void:
	var drill := _make_entry("v1", 0, 1, [&"Soul.types.Tool"], [], 4.0, 100.0)
	var wolf_left := _make_entry("v1", 1, 1, [&"Soul.types.Wolf"], [], 3.0, 10.0)
	var wolf_right := _make_entry("v1", 2, 1, [&"Soul.types.Wolf"], [], 3.0, 10.0)

	var add_aura := SoulAura.new()
	add_aura.target_attr = SoulAttrKeys.DAMAGE
	add_aura.op = SoulAura.Op.ADD
	add_aura.value = 20.0

	var mul_aura := SoulAura.new()
	mul_aura.target_attr = SoulAttrKeys.DAMAGE
	mul_aura.op = SoulAura.Op.MUL
	mul_aura.value = 0.5

	var derived_poison := SoulAura.new()
	derived_poison.target_attr = SoulAttrKeys.POISON
	derived_poison.op = SoulAura.Op.DERIVED
	derived_poison.derived_source = SoulAura.DerivedSource.SELF_ATTR
	derived_poison.source_attr = SoulAttrKeys.DAMAGE
	derived_poison.value = 0.1
	derived_poison.round_mode = SoulAura.RoundMode.FLOOR

	var wolf_filter := SoulFilter.new()
	wolf_filter.required_types = [&"Soul.types.Wolf"]
	var pack_aura := SoulAura.new()
	pack_aura.target_attr = SoulAttrKeys.DAMAGE
	pack_aura.op = SoulAura.Op.DERIVED
	pack_aura.derived_source = SoulAura.DerivedSource.BOARD_COUNT
	pack_aura.count_filter = wolf_filter
	pack_aura.value = 15.0

	drill.auras = [derived_poison, mul_aura, add_aura, pack_aura]
	var board := [drill, wolf_left, wolf_right]

	SoulAuraSolver.recompute(board)
	SoulAuraSolver.recompute(board)

	ctx.check(
		is_equal_approx(drill.attributes.get_pre_derived(SoulAttrKeys.DAMAGE), 180.0),
		"电钻 Stage 1+2 伤害应为 (100+20)*1.5=180，实际=%.2f" % drill.attributes.get_pre_derived(SoulAttrKeys.DAMAGE)
	)
	ctx.check(
		is_equal_approx(drill.attributes.get_value(SoulAttrKeys.DAMAGE), 210.0),
		"电钻含 2 狼 BOARD_COUNT 派生后伤害应为 180+30=210，实际=%.2f" % drill.attributes.get_value(SoulAttrKeys.DAMAGE)
	)
	ctx.check(
		is_equal_approx(drill.attributes.get_value(SoulAttrKeys.POISON), 18.0),
		"电钻 0.1×pre_derived 剧毒派生应为 floor(180*0.1)=18，实际=%.2f" % drill.attributes.get_value(SoulAttrKeys.POISON)
	)


func _test_vessel_aura_scoping(ctx: ScenarioContext) -> void:
	var in_lamp := _make_entry("vessel_lamp", 0, 1, [&"Soul.types.Wolf"], [], 3.0, 20.0)
	var out_lamp := _make_entry("vessel_other", 0, 1, [&"Soul.types.Wolf"], [], 3.0, 20.0)

	var lamp_aura := SoulAura.new()
	lamp_aura.target_attr = SoulAttrKeys.DAMAGE
	lamp_aura.op = SoulAura.Op.ADD
	lamp_aura.value = 10.0

	SoulAuraSolver.recompute(
		[in_lamp, out_lamp],
		[{"container_name": "vessel_lamp", "aura": lamp_aura}]
	)
	ctx.check(
		is_equal_approx(in_lamp.attributes.get_value(SoulAttrKeys.DAMAGE), 30.0),
		"煤油灯容器内魂灵应获得 +10 伤害（30），实际=%.2f" % in_lamp.attributes.get_value(SoulAttrKeys.DAMAGE)
	)
	ctx.check(
		is_equal_approx(out_lamp.attributes.get_value(SoulAttrKeys.DAMAGE), 20.0),
		"其他魂器内魂灵不应吃到煤油灯容器光环（20），实际=%.2f" % out_lamp.attributes.get_value(SoulAttrKeys.DAMAGE)
	)


func _make_entry(
	container_name: String,
	column: int,
	width: int,
	types: Array[StringName],
	tags: Array[StringName],
	cooldown: float,
	damage: float
) -> MockSoulEntry:
	var entry := MockSoulEntry.new()
	entry.soul = SoulData.new()
	entry.soul.types = types
	entry.soul.tags = tags
	entry.slot = SoulSlot.new()
	entry.slot.soul = entry.soul
	entry.slot.container_name = container_name
	entry.slot.column = column
	entry.slot.width = width
	entry.attributes = SoulAttributes.new()
	if cooldown > 0.0:
		entry.attributes.set_base(SoulAttrKeys.COOLDOWN_MAX, cooldown)
	if damage > 0.0:
		entry.attributes.set_base(SoulAttrKeys.DAMAGE, damage)
	return entry

func _test_preview_for_vessels_preserves_containers(ctx: ScenarioContext) -> void:
	var v1 := SoulVesselData.new()
	v1.item_name = "魂器A"
	v1.container_columns = 4
	v1.container_rows = 2
	var v2 := SoulVesselData.new()
	v2.item_name = "魂器B"
	v2.container_columns = 4
	v2.container_rows = 2

	var same_filter := SoulFilter.new()
	same_filter.position_scope = SoulFilter.PositionScope.SAME_VESSEL
	var same_aura := SoulAura.new()
	same_aura.target_attr = SoulAttrKeys.DAMAGE
	same_aura.op = SoulAura.Op.DERIVED
	same_aura.derived_source = SoulAura.DerivedSource.BOARD_COUNT
	same_aura.count_filter = same_filter
	same_aura.value = 10.0

	var target := SoulData.new()
	target.item_name = "同器测试魂灵"
	target.category = "SOUL"
	target.columns = 1
	target.rows = 2
	target.base_attributes = {SoulAttrKeys.DAMAGE: 20.0}
	var auras: Array[SoulAura] = [same_aura]
	target.auras = auras

	var mate := SoulData.new()
	mate.item_name = "同器队友"
	mate.category = "SOUL"
	mate.columns = 1
	mate.rows = 2

	var outsider := SoulData.new()
	outsider.item_name = "异器魂灵"
	outsider.category = "SOUL"
	outsider.columns = 1
	outsider.rows = 2

	v1.ensure_contents().add_item(target)
	v1.ensure_contents().add_item(mate)
	v2.ensure_contents().add_item(outsider)

	var preview := SoulPreview.for_vessels(target, [v1, v2])
	ctx.check(
		is_equal_approx(preview.total_damage(), 40.0),
		"SoulPreview.for_vessels 应正确识别同魂器 2 颗（20+2*10=40），实际=%.1f" % preview.total_damage()
	)
