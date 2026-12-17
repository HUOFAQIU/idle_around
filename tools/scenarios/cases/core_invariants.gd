extends ScenarioCase

const ModLoaderScript: GDScript = preload("res://scripts/mod/mod_loader.gd")
const VesselStudioIoScript: GDScript = preload("res://engine_tools/workbench/vessel/vessel_studio_io.gd")


func case_name() -> StringName:
	return &"core_invariants"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	_test_clean_startup_state(ctx)
	_test_mod_and_content_validators(ctx)
	_test_mod_load_order_and_states(ctx)
	_test_color_catalog_validator(ctx)
	_test_vessel_tooltip_does_not_mutate_template(ctx)
	_test_vessel_tooltip_grid_order(ctx)
	_test_vessel_workbench_limits(ctx)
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
	var weather_ids := ContentDB.get_weather_ids()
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
	var soul_ids := ContentDB.get_soul_ids()
	ctx.check(soul_ids.size() >= 14, "核心魂灵数量应至少为 14，实际=%d" % soul_ids.size())
	var placeholder_rx := RegEx.new()
	placeholder_rx.compile("\\{[a-zA-Z0-9_]+\\}")
	for soul_id in soul_ids:
		var soul := ContentDB.get_soul(soul_id)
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
	for vessel_id in ContentDB.get_vessel_ids():
		var vessel := ContentDB.get_vessel(vessel_id)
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
	for monster_id in ContentDB.get_monster_ids():
		var monster := ContentDB.get_monster(monster_id)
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

	var slots := BattleLoadoutBuilder.collect_combat_slots(Equipment.combat_vessels_in(equip))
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


func _test_mod_load_order_and_states(ctx: ScenarioContext) -> void:
	_test_live_mod_load_order(ctx)
	_test_mod_order(ctx)
	_test_independent_mounts(ctx)
	_test_mod_reference_scope(ctx)


func _test_live_mod_load_order(ctx: ScenarioContext) -> void:
	var load_order := ModLoader.get_load_order()
	var expected_order: Array[StringName] = []
	for mod in ModLoader.get_mods():
		if mod.is_loaded():
			expected_order.append(mod.id)
	ctx.equal(
			load_order.size(),
			expected_order.size(),
			"get_load_order() 数量应与已加载 mod 一致"
	)
	for mod_id in load_order:
		ctx.check(expected_order.has(mod_id), "get_load_order() 不应包含未加载 mod：%s" % mod_id)
	for entry in ModLoader.get_mod_list():
		var mod_id := StringName(String(entry.get("id", "")))
		var load_state := int(entry.get("load_state", ModInfo.LoadState.PENDING))
		var load_index := int(entry.get("load_index", -1))
		if ModInfo.is_loaded_state(load_state):
			ctx.equal(load_index, load_order.find(mod_id), "已加载 mod 的 load_index 应匹配")
		else:
			ctx.equal(load_index, -1, "未加载 mod 的 load_index 应为 -1")


func _test_mod_order(ctx: ScenarioContext) -> void:
	var core := _make_test_mod(&"core")
	core.source = ModInfo.Source.BUILTIN
	var mods: Array[ModInfo] = [
		_make_test_mod(&"zzz"), _make_test_mod(&"bbb"), core, _make_test_mod(&"aaa"),
	]
	var order := ModConfig.ordered_ids(mods, [&"bbb", &"core", &"unknown", &"bbb"])
	ctx.equal(order, [&"core", &"bbb", &"aaa", &"zzz"], "Core 优先，未排序项按 ID 追加")
	ctx.equal(ModLoader.get_load_order()[0], &"core", "Core 应先于第三方 Mod 加载")
	var entries := ContentDB.get_soul_entries()
	ctx.check(not entries.is_empty(), "ContentDB 应收到魂灵登记")
	for entry in entries:
		ctx.equal(ContentDB.get_soul(entry.content_id), entry.resource, "查询应返回同一份资源")
		ctx.check(ModLoader.get_load_order().has(entry.mod_id), "登记来源应为已加载 Mod")


func _test_independent_mounts(ctx: ScenarioContext) -> void:
	var off := _make_test_mod(&"off")
	off.load_state = ModInfo.LoadState.DISABLED
	off.configured_enabled = false
	var bad_override := _make_test_mod(&"bad_override")
	var loose := _make_test_mod(&"loose")
	var bad_pack := _make_test_mod(&"bad_pack", "res://missing.pck")
	var pack := _make_test_mod(&"pack", "res://ok.pck")
	var candidates: Array[ModInfo] = [off, bad_override, loose, bad_pack, pack]
	var mounted: Array[StringName] = []
	var loaded: Array[ModInfo] = ModLoaderScript.mount_candidates(
			candidates,
			func(mod: ModInfo) -> bool: return mod.id != &"bad_override",
			func(mod: ModInfo) -> bool:
				mounted.append(mod.id)
				return mod.id == &"pack"
	)
	ctx.equal(off.load_state, ModInfo.LoadState.DISABLED, "禁用项不参与挂载")
	ctx.equal(bad_override.load_state, ModInfo.LoadState.BLOCKED, "非法覆盖只阻止本包")
	ctx.equal(bad_pack.load_state, ModInfo.LoadState.MOUNT_FAILED, "错误包应标记为挂载失败")
	ctx.equal(loose.load_state, ModInfo.LoadState.LOADED_LOOSE, "目录应正常加载")
	ctx.equal(pack.load_state, ModInfo.LoadState.LOADED_PACK, "后续 PCK 应继续挂载")
	ctx.equal(mounted, [&"bad_pack", &"pack"], "只挂载启用的合法 PCK")
	ctx.equal(loaded, [loose, pack], "只返回成功项，保持用户顺序")
	pack.configured_enabled = false
	ctx.check(pack.is_loaded() and pack.has_pending_enabled_change(), "修改配置重启生效")


func _test_mod_reference_scope(ctx: ScenarioContext) -> void:
	var mod := _make_test_mod(&"local")
	mod.load_state = ModInfo.LoadState.LOADED_LOOSE
	var errors: Array[String] = []
	var report := func(_mod: ModInfo, message: String) -> void: errors.append(message)
	var validator := ModContentValidator.new(report)
	var data := MapData.new()
	var spawn := MapSpawnPoolEntry.new()
	data.boss_entry = spawn
	spawn.monster_id = &"local:boss_monster"
	ctx.check(validator.validate_references(mod, data), "可以使用本包怪物")
	spawn.monster_id = &"boss_monster"
	ctx.check(validator.validate_references(mod, data), "可以使用 Core 怪物")
	spawn.monster_id = &"other:boss_monster"
	ctx.check(not validator.validate_references(mod, data), "禁止使用其他包的怪物")
	mod.manifest.overrides.append("res://mods/other/asset.tres")
	ctx.check(not validator.validate_override_paths(mod), "禁止覆盖其他包")
	var monster := MonsterData.new()
	var lookup := func(kind: int, _id: StringName) -> Resource:
		if kind == ContentKind.Kind.MAP:
			return data
		return monster
	var applier := ModInjectionApplier.new(lookup, report)
	mod.manifest.injections = [
		{"target_kind": "map", "target_id": "other:a_map", "pool": "mob_pool", "monster_id": "boss_monster"},
		{"target_kind": "map", "target_id": "a_map", "pool": "mob_pool", "monster_id": "other:boss_monster"},
		{"target_kind": "map", "target_id": "a_map", "pool": "mob_pool", "monster_id": "local:boss_monster"},
	]
	applier.apply_all([mod])
	ctx.equal(errors.size(), 4, "非法引用、覆盖和两条非法注入应各报告一次")
	ctx.equal(data.mob_pool.size(), 1, "只有向 Core 注入本包怪物可以成功")
	if not data.mob_pool.is_empty():
		ctx.equal(data.mob_pool[0].monster_id, &"local:boss_monster", "保留合法注入")


func _make_test_mod(id: StringName, pack_path: String = "") -> ModInfo:
	var mod := ModInfo.new()
	mod.id = id
	mod.manifest = ModManifest.new()
	mod.manifest.id = id
	mod.pack_path = pack_path
	return mod


func _test_vessel_tooltip_grid_order(ctx: ScenarioContext) -> void:
	var template := _make_vessel("测试魂器", "COMBAT", 6, 2)
	var blocks: Array[String] = ["列行统一测试"]
	template.tooltip_blocks = blocks
	var plain := VesselTooltip.build(template, TooltipText.Format.PLAIN)
	ctx.check(template.contents == null, "6x2 模板构建 Tooltip 不得创建 contents")
	var sep := VesselTooltip.GRID_SEPARATOR_FORMAT % [6, 2]
	var lines := plain.split("\n")
	var sep_idx := lines.find(sep)
	ctx.check(sep_idx >= 0 and sep_idx + 2 < lines.size(), "Tooltip 应包含 6x2 网格分隔行与两行格子")
	if sep_idx >= 0 and sep_idx + 2 < lines.size():
		ctx.equal(lines[sep_idx + 1], "* * * * * *", "6x2 模板第一行应为 6 列")
		ctx.equal(lines[sep_idx + 2], "* * * * * *", "6x2 模板第二行应为 6 列")
		ctx.equal(lines[sep_idx + 3], TooltipText.SEPARATOR, "6x2 模板网格应恰好 2 行")

	var instance := template.make_instance() as SoulVesselData
	var item_a := ItemData.new()
	item_a.category = "SOUL"
	item_a.item_name = "甲"
	item_a.columns = 1
	item_a.rows = 2
	var item_b := ItemData.new()
	item_b.category = "SOUL"
	item_b.item_name = "乙"
	item_b.columns = 2
	item_b.rows = 1
	var contents := instance.ensure_contents()
	ctx.check(not contents.try_add_to_grid(item_a, Vector2i(1, 0)).is_empty(), "放入 1x2 物品甲")
	ctx.check(not contents.try_add_to_grid(item_b, Vector2i(3, 1)).is_empty(), "放入 2x1 物品乙")
	var inst_lines := VesselTooltip.build(instance, TooltipText.Format.PLAIN).split("\n")
	var inst_sep := inst_lines.find(sep)
	if inst_sep >= 0 and inst_sep + 2 < inst_lines.size():
		ctx.equal(inst_lines[inst_sep + 1], "* 甲 * * * *", "实例第一行应横向展示 6 列")
		ctx.equal(inst_lines[inst_sep + 2], "* 甲 * 乙 乙 *", "实例第二行应横向展示 6 列")


func _test_vessel_workbench_limits(ctx: ScenarioContext) -> void:
	var blocks: Array[String] = ["工坊校验测试"]
	var template := _make_vessel("测试魂器", "COMBAT", 6, 2)
	template.tooltip_blocks = blocks
	var expected_bbcode := "[font_size=24][u]%s[/u][/font_size]\n%s" % [
		TooltipText.escape_bbcode(template.item_name),
		VesselTooltip.build(template, TooltipText.Format.BBCODE),
	]
	ctx.equal(
			VesselStudioIoScript.build_tooltip_bbcode(template),
			expected_bbcode,
			"工坊预览 BBCode 应与 VesselTooltip 一致"
	)

	var v_ok := _make_vessel("合规战斗", "COMBAT", 6, 2)
	v_ok.columns = 9
	v_ok.rows = 2
	v_ok.tooltip_blocks = blocks
	ctx.check(
			VesselStudioIoScript.validate_vessel({"vessel": v_ok, "registered": true}).is_empty(),
			"COMBAT 9x2 外形占格应校验通过"
	)
	var v_bad := _make_vessel("超限战斗", "COMBAT", 6, 2)
	v_bad.columns = 9
	v_bad.rows = 3
	v_bad.tooltip_blocks = blocks
	var bad_errs: Array[String] = VesselStudioIoScript.validate_vessel(
			{"vessel": v_bad, "registered": true}
	)
	ctx.check(not bad_errs.is_empty(), "COMBAT 9x3 外形占格应校验失败")
	if not bad_errs.is_empty():
		ctx.check(bad_errs[0].contains("9×2"), "报错文案应提示上限 9×2")
	var v_tool := _make_vessel("合规工具", "TOOL", 2, 2)
	v_tool.columns = 2
	v_tool.rows = 3
	v_tool.tooltip_blocks = blocks
	ctx.check(
			VesselStudioIoScript.validate_vessel({"vessel": v_tool, "registered": true}).is_empty(),
			"TOOL 2x3 外形占格应校验通过"
	)
