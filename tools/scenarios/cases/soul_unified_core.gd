extends ScenarioCase


class MockSoulEntry:
	extends RefCounted

	var soul: SoulData
	var slot: SoulSlot
	var attributes: SoulAttributes
	var tooltip_vars: Dictionary = {}


class DrillTestSoul:
	extends SoulData

	func compute_auras(ctx: SoulAuraCtx) -> void:
		ctx.add_self(SoulAttrKeys.DAMAGE, 20.0)
		ctx.mul_self(SoulAttrKeys.DAMAGE, 0.5)

	func compute_derived(ctx: SoulAuraCtx) -> void:
		var pre := ctx.self_pre_derived(SoulAttrKeys.DAMAGE)
		ctx.add_derived(SoulAttrKeys.POISON, floorf(pre * 0.1))
		ctx.add_derived(SoulAttrKeys.DAMAGE, 15.0 * float(ctx.count_type(&"Wolf")))


class SameVesselTestSoul:
	extends SoulData

	func compute_derived(ctx: SoulAuraCtx) -> void:
		ctx.add_derived(SoulAttrKeys.DAMAGE, 10.0 * float(ctx.same_vessel().size()))


func case_name() -> StringName:
	return &"soul_unified_core"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	_test_attributes_three_layers_and_clamps(ctx)
	_test_attributes_emotion_seeding(ctx)
	_test_aura_ctx_queries_and_stages(ctx)
	_test_vessel_stat_bonuses_scoping(ctx)
	_test_preview_for_vessels_preserves_containers(ctx)
	_test_scripted_soul_clone_and_tooltip(ctx)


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


func _test_aura_ctx_queries_and_stages(ctx: ScenarioContext) -> void:
	var drill_soul := DrillTestSoul.new()
	drill_soul.set_size(SoulData.Size.SMALL)
	drill_soul.set_types([&"Tool"])

	var drill := _make_entry("v1", 0, 1, drill_soul, 4.0, 100.0)
	var wolf_left := _make_entry("v1", 1, 1, _plain_soul([&"Wolf"], [&"Small"]), 3.0, 10.0)
	var wolf_right := _make_entry("v1", 2, 1, _plain_soul([&"Wolf"], [&"Small", &"Burn"]), 3.0, 10.0)
	var other_vessel := _make_entry("v2", 0, 1, _plain_soul([&"Tool"], [&"Small"]), 2.0, 15.0)
	var board := [drill, wolf_left, wolf_right, other_vessel]

	var aura_ctx := SoulAuraCtx.new(wolf_left, board, true)
	ctx.equal(aura_ctx.left(), drill, "SoulAuraCtx.left() 应匹配左侧紧邻")
	ctx.equal(aura_ctx.right(), wolf_right, "SoulAuraCtx.right() 应匹配右侧紧邻")
	ctx.equal(aura_ctx.adjacent().size(), 2, "SoulAuraCtx.adjacent() 应匹配左右 2 颗同容器魂灵")
	ctx.equal(aura_ctx.same_vessel(false).size(), 2, "SoulAuraCtx.same_vessel(false) 不应包含跨魂器魂灵")
	ctx.equal(aura_ctx.count_type(&"Wolf"), 2, "SoulAuraCtx.count_type 支持短名统计")
	ctx.equal(aura_ctx.count_tag(&"Burn"), 1, "SoulAuraCtx.count_tag 支持短名统计")

	var off_board_ctx := SoulAuraCtx.new(drill, [drill], false)
	ctx.equal(off_board_ctx.count_type(&"Tool"), 0, "脱板预览 on_board=false 时棋盘计数应为 0")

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


func _test_vessel_stat_bonuses_scoping(ctx: ScenarioContext) -> void:
	var in_lamp := _make_entry("vessel_lamp", 0, 1, _plain_soul([&"Wolf"], []), 3.0, 20.0)
	var out_lamp := _make_entry("vessel_other", 0, 1, _plain_soul([&"Wolf"], []), 3.0, 20.0)

	var lamp := SoulVesselData.new()
	lamp.item_name = "测试煤油灯"
	lamp.stat_bonuses = {SoulAttrKeys.DAMAGE: 10.0}

	SoulAuraSolver.recompute(
			[in_lamp, out_lamp],
			[{"container_name": "vessel_lamp", "vessel": lamp}]
	)
	ctx.check(
			is_equal_approx(in_lamp.attributes.get_value(SoulAttrKeys.DAMAGE), 30.0),
			"煤油灯容器内魂灵应获得 +10 伤害（30），实际=%.2f" % in_lamp.attributes.get_value(SoulAttrKeys.DAMAGE)
	)
	ctx.check(
			is_equal_approx(out_lamp.attributes.get_value(SoulAttrKeys.DAMAGE), 20.0),
			"其他魂器内魂灵不应吃到煤油灯容器光环（20），实际=%.2f" % out_lamp.attributes.get_value(SoulAttrKeys.DAMAGE)
	)


func _test_preview_for_vessels_preserves_containers(ctx: ScenarioContext) -> void:
	var v1 := SoulVesselData.new()
	v1.item_name = "魂器A"
	v1.container_columns = 4
	v1.container_rows = 2
	var v2 := SoulVesselData.new()
	v2.item_name = "魂器B"
	v2.container_columns = 4
	v2.container_rows = 2

	var target := SameVesselTestSoul.new()
	target.item_name = "同器测试魂灵"
	target.set_size(SoulData.Size.SMALL)
	target.base_attributes = {SoulAttrKeys.DAMAGE: 20.0}

	var mate := _plain_soul([], [])
	mate.item_name = "同器队友"
	mate.set_size(SoulData.Size.SMALL)

	var outsider := _plain_soul([], [])
	outsider.item_name = "异器魂灵"
	outsider.set_size(SoulData.Size.SMALL)

	v1.ensure_contents().add_item(target)
	v1.ensure_contents().add_item(mate)
	v2.ensure_contents().add_item(outsider)

	var preview := SoulPreview.for_vessels(target, [v1, v2])
	ctx.check(
			is_equal_approx(preview.total_damage(), 40.0),
			"SoulPreview.for_vessels 应正确识别同魂器 2 颗（20+2*10=40），实际=%.1f" % preview.total_damage()
	)


func _test_scripted_soul_clone_and_tooltip(ctx: ScenarioContext) -> void:
	var kong_lang := ModLoader.get_soul(&"kong_lang_soul")
	ctx.check(kong_lang != null, "ModLoader 应加载脚本化恐狼魂灵")
	if kong_lang == null:
		return
	var clone := kong_lang.make_instance() as SoulData
	ctx.check(clone != null and clone.get_script() == kong_lang.get_script(), "make_instance 必须保留魂灵子类脚本")
	clone.emotions = {&"damage": 100, &"cooldown": 100, &"cast_times": 100}
	ctx.check(kong_lang.emotions.is_empty(), "修改克隆体 emotions 不得污染模板")
	var base_tip := SoulTooltip.build(clone, TooltipText.Format.PLAIN)
	ctx.check(base_tip.contains("100") and base_tip.contains("+20"), "泛化 Tooltip 应替换属性与自定义变量占位符：%s" % base_tip)
	ctx.check(not base_tip.contains("{") and not base_tip.contains("}"), "Tooltip 不得残留未替换占位符")


func _plain_soul(p_types: Array[StringName], p_tags: Array[StringName]) -> SoulData:
	var s := SoulData.new()
	s.set_types(p_types)
	s.set_tags(p_tags)
	return s


func _make_entry(
		container_name: String,
		column: int,
		width: int,
		soul: SoulData,
		cooldown: float,
		damage: float
) -> MockSoulEntry:
	var entry := MockSoulEntry.new()
	entry.soul = soul
	entry.slot = SoulSlot.new()
	entry.slot.soul = soul
	entry.slot.container_name = container_name
	entry.slot.column = column
	entry.slot.width = width
	entry.attributes = SoulAttributes.new()
	if cooldown > 0.0:
		entry.attributes.set_base(SoulAttrKeys.COOLDOWN_MAX, cooldown)
	if damage > 0.0:
		entry.attributes.set_base(SoulAttrKeys.DAMAGE, damage)
	return entry
