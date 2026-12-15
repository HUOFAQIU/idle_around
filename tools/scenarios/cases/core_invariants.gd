extends ScenarioCase


func case_name() -> StringName:
	return &"core_invariants"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	_test_clean_startup_state(ctx)
	_test_mod_and_content_validators(ctx)
	_test_color_catalog_validator(ctx)
	_test_vessel_tooltip_does_not_mutate_template(ctx)
	await _test_vessel_name_labels_hidden(ctx)
	_test_collect_combat_slots_order(ctx)
	_test_headless_battle_unit_setup(ctx)


func _test_clean_startup_state(ctx: ScenarioContext) -> void:
	ctx.check(
			SaveManager.get_active_slot() == -1,
			"干净启动时 SaveManager 不应激活槽位，实际=%d" % SaveManager.get_active_slot()
	)
	ctx.check(
			GameFlow.get_state() == GameFlow.State.NO_SESSION,
			"干净启动时 GameFlow 应为 NO_SESSION，实际=%d" % GameFlow.get_state()
	)


func _test_mod_and_content_validators(ctx: ScenarioContext) -> void:
	var mod_errors := ModLoader.get_errors()
	ctx.check(
			mod_errors.is_empty(),
			"ModLoader 启动不应报错：%s" % "; ".join(PackedStringArray(mod_errors))
	)
	var core_errors := CoreContentValidator.validate()
	ctx.check(
			core_errors.is_empty(),
			"CoreContentValidator 不应报错：%s" % "; ".join(PackedStringArray(core_errors))
	)
	_check_soul_content(ctx)
	_check_vessels_and_monsters(ctx)
	var weather_ids := ModLoader.get_weather_ids()
	ctx.check(weather_ids.has(WeatherCatalog.CLEAR_WEATHER_ID), "核心天气应包含 clear_weather")
	ctx.check(weather_ids.has(WeatherCatalog.RAIN_WEATHER_ID), "核心天气应包含 rain_weather")
	var weather_problems := WeatherCatalog.collect_problems()
	ctx.check(
			weather_problems.is_empty(),
			"WeatherCatalog 校验失败：%s" % "; ".join(PackedStringArray(weather_problems))
	)
	var map_problems := MapCatalog.collect_problems()
	ctx.check(
			map_problems.is_empty(),
			"MapCatalog 校验失败：%s" % "; ".join(PackedStringArray(map_problems))
	)


func _check_soul_content(ctx: ScenarioContext) -> void:
	var soul_ids := ModLoader.get_soul_ids()
	ctx.check(soul_ids.size() >= 14, "核心魂灵数量应至少为 14，实际=%d" % soul_ids.size())
	var placeholder_rx := RegEx.new()
	placeholder_rx.compile("\\{[a-zA-Z0-9_]+\\}")
	for soul_id in soul_ids:
		var soul := ModLoader.get_soul(soul_id)
		var problems := soul.collect_problems() if soul != null else ["空魂灵"]
		ctx.check(
				problems.is_empty(),
				"魂灵 %s 校验失败：%s" % [soul_id, "; ".join(PackedStringArray(problems))]
		)
		if soul != null:
			ctx.check(soul.icon != null, "魂灵 %s 必须配置 icon" % soul_id)
			var tip_plain := SoulTooltip.build(soul, TooltipText.Format.PLAIN)
			ctx.check(not tip_plain.is_empty(), "魂灵 %s Tooltip 不能为空" % soul_id)
			ctx.check(
					placeholder_rx.search(tip_plain) == null,
					"魂灵 %s Tooltip 不应残留未替换占位符：%s" % [soul_id, tip_plain]
			)
			for soul_type in soul.types:
				ctx.check(
						SoulText.TYPE_NAMES.has(soul_type),
						"魂灵 %s 的类型 %s 未在 SoulText.TYPE_NAMES 登记中文名" % [soul_id, soul_type]
				)
			if soul.material is ShaderMaterial:
				var mat := soul.material as ShaderMaterial
				var enable_val: Variant = mat.get_shader_parameter(&"enable")
				if enable_val != null:
					ctx.check(
							is_zero_approx(float(enable_val)),
							"魂灵 %s 扫描线材质默认 enable 应为 0.0，实际=%s" % [soul_id, str(enable_val)]
					)


func _check_vessels_and_monsters(ctx: ScenarioContext) -> void:
	for vessel_id in ModLoader.get_vessel_ids():
		var vessel := ModLoader.get_vessel(vessel_id)
		var problems := vessel.collect_problems() if vessel != null else ["空魂器"]
		ctx.check(
				problems.is_empty(),
				"魂器 %s 校验失败：%s" % [vessel_id, "; ".join(PackedStringArray(problems))]
		)
		if vessel != null:
			ctx.check(vessel.icon != null, "魂器 %s 必须配置 icon" % vessel_id)
			ctx.check(not vessel.item_name.strip_edges().is_empty(), "魂器 %s 名称不能为空" % vessel_id)
			var tip_plain := VesselTooltip.build(vessel, TooltipText.Format.PLAIN)
			ctx.check(not tip_plain.is_empty(), "魂器 %s Tooltip 不能为空" % vessel_id)
	for monster_id in ModLoader.get_monster_ids():
		var monster := ModLoader.get_monster(monster_id)
		var problems := monster.collect_problems() if monster != null else ["空怪物"]
		ctx.check(
				problems.is_empty(),
				"怪物 %s 校验失败：%s" % [monster_id, "; ".join(PackedStringArray(problems))]
		)
		if monster != null:
			ctx.equal(
					monster.soul_list().size(),
					monster.soul_entries.size(),
					"怪物 %s 携带的 soul_id 必须全部有效解析" % monster_id
			)


func _test_color_catalog_validator(ctx: ScenarioContext) -> void:
	var errors := GameColorCatalog.validate()
	ctx.check(
			errors.is_empty(),
			"GameColorCatalog 校验失败：%s" % "; ".join(PackedStringArray(errors))
	)
	var palette := GameColorCatalog.colors()
	ctx.equal(palette.get("SHIELD"), Color("#f4cf20"), "护盾保留原有黄色")
	ctx.equal(palette.get("FACE_ACCENT"), GameTheme.FACE_ACCENT, "颜色目录包含 UI 配色")
	ctx.check(GameColorCatalog.ungrouped().is_empty(), "所有颜色均应归类")
	ctx.equal(GameColorCatalog.terminal_palette()["colors"].size(), 16, "终端保留 16 种基础色")
	ctx.check(GameColors.CRIT.v < GameColors.DAMAGE.v, "暴击色比伤害色更暗")
	ctx.near(GameColors.CRIT.h, GameColors.DAMAGE.h, 0.005, "暴击与伤害保持相同色相")
	ctx.equal(
			TooltipText.to_bbcode("暴击率 20%\n护盾"),
			"[color=#%s]暴击率 20%%[/color]\n[color=#f4cf20]护盾[/color]" % GameColors.CRIT.to_html(false),
			"提示框使用统一的暴击与护盾颜色"
	)
	ctx.equal(TooltipText.to_ansi("护盾"), "\u001b[38;2;244;207;32m护盾\u001b[0m", "终端护盾为黄色")
	var battle := BattleManager.new()
	battle.setup()
	var colors: Array[Color] = []
	var _adapter := BattleLogAdapter.new(battle.events, func(_line: String, color: Color) -> void:
		colors.append(color)
	)
	battle.log_line("护盾", GameColors.SHIELD)
	ctx.equal(colors, [GameColors.SHIELD], "战斗日志传递原生颜色")
	battle.free()


func _test_vessel_tooltip_does_not_mutate_template(ctx: ScenarioContext) -> void:
	var template := SoulVesselData.new()
	template.item_name = "模板魂器"
	template.container_columns = 2
	template.container_rows = 2
	var blocks: Array[String] = ["只读测试"]
	template.tooltip_blocks = blocks
	ctx.check(template.contents == null, "新模板 contents 初始应为 null")
	var rendered := VesselTooltip.build(template)
	ctx.check(not rendered.is_empty(), "VesselTooltip.build 应返回非空文案")
	ctx.check(
			template.contents == null,
			"VesselTooltip.build 不得触发 ensure_contents() 污染模板"
	)


func _test_vessel_name_labels_hidden(ctx: ScenarioContext) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var root := tree.root
	var vessel := SoulVesselData.new()
	vessel.item_name = "测试魂器"
	var soul := SoulData.new()
	soul.item_name = "测试魂灵"
	var map_item := MapItemData.new()
	map_item.item_name = "测试地图"
	for data: ItemData in [vessel, soul, map_item]:
		var view := ItemView.new(data, 96)
		root.add_child(view)
		var label: Label = view.get_node_or_null("ItemNameLabel")
		if data == vessel:
			ctx.check(label == null, "魂器不应创建 ItemNameLabel")
		else:
			ctx.check(label is Label and label.text == data.item_name, "%s 应显示正确名称" % data.item_name)
		root.remove_child(view)
		view.free()

	var win := preload("res://windows/Collection/collection_window.tscn").instantiate() as CollectionWindow
	root.add_child(win)
	win.vessel_button.pressed.emit()
	ctx.check(win.entry_grid.get_child_count() > 0, "见闻魂器页应有条目")
	for cell in win.entry_grid.get_children():
		ctx.check(cell.get_child_count() == 1 and cell.get_child(0) is Button, "魂器格子应仅有图标按钮")
		ctx.check(cell.find_children("*", "Label", true, false).is_empty(), "魂器格子不应显示名称")
	win.soul_button.pressed.emit()
	ctx.check(win.entry_grid.get_child_count() > 0, "见闻魂灵页应有条目")
	for cell in win.entry_grid.get_children():
		ctx.check(not cell.find_children("*", "Label", false, false).is_empty(), "魂灵格子应保留名称标签")
	root.remove_child(win)
	win.free()


func _test_collect_combat_slots_order(ctx: ScenarioContext) -> void:
	var equip := ContainerData.new("test_equip", 6, 4, ["VESSEL"])
	var v_right := _make_vessel("右魂器", "COMBAT", 3, 2)
	var v_left := _make_vessel("左魂器", "COMBAT", 3, 2)
	var v_tool := _make_vessel("工具魂器", "TOOL", 2, 2)

	var s_right_b := _make_soul("右B")
	var s_right_a := _make_soul("右A")
	v_right.ensure_contents().try_add_to_grid(s_right_b, Vector2i(2, 0))
	v_right.ensure_contents().try_add_to_grid(s_right_a, Vector2i(0, 0))

	var s_left := _make_soul("左A")
	v_left.ensure_contents().try_add_to_grid(s_left, Vector2i(0, 0))

	var s_tool := _make_soul("工具魂")
	v_tool.ensure_contents().try_add_to_grid(s_tool, Vector2i(0, 0))

	equip.try_add_to_grid(v_right, Vector2i(2, 0))
	equip.try_add_to_grid(v_left, Vector2i(0, 0))
	equip.try_add_to_grid(v_tool, Vector2i(4, 0))

	var slots := SoulVesselData.collect_combat_slots(equip)
	var names := PackedStringArray()
	for slot in slots:
		names.append(slot.soul.item_name)
	ctx.check(
			names == PackedStringArray(["左A", "右A", "右B"]),
			"collect_combat_slots 应按 (x, y) 排魂器与魂灵并跳过 TOOL，实际=%s" % ", ".join(names)
	)


func _test_headless_battle_unit_setup(ctx: ScenarioContext) -> void:
	var unit := BattleUnit.create_headless(BattleUnit.Team.PLAYER)
	ctx.check(unit.asc != null, "BattleUnit.create_headless 应初始化 CombatComponent")
	ctx.check(unit.brain != null, "BattleUnit.create_headless 应初始化 BattleBrain")
	unit.free()


func _make_vessel(v_name: String, kind: String, cols: int, rows: int) -> SoulVesselData:
	var vessel := SoulVesselData.new()
	vessel.item_name = v_name
	vessel.category = "VESSEL"
	vessel.vessel_kind = kind
	vessel.columns = 2
	vessel.rows = 2
	vessel.container_columns = cols
	vessel.container_rows = rows
	return vessel


func _make_soul(s_name: String) -> SoulData:
	var soul := SoulData.new()
	soul.item_name = s_name
	soul.category = "SOUL"
	soul.columns = 1
	soul.rows = 2
	return soul
