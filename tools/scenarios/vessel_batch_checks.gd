class_name VesselBatchChecks
extends RefCounted


static func test_character_vessel_batch_buttons(
		ctx: ScenarioContext,
		ui: GameUI,
		tree: SceneTree,
		template: SoulVesselData
) -> void:
	var equip_grid := Equipment.vessel_grid()
	var bag_page := Warehouse.get_page_container(Warehouse.PAGE_COUNT - 1)
	if equip_grid == null or bag_page == null:
		ctx.check(false, "批量魂器按钮测试需要有效魂器栏和仓库末页")
		return
	equip_grid.clear()
	bag_page.clear()
	ui.close_all_panels()
	await tree.process_frame

	ui.open_panel(&"character")
	await tree.process_frame
	var char_win := ui.get_panel(&"character") as CharacterWindow
	ctx.check(char_win != null, "应能打开人物窗口")
	if char_win == null:
		return
	_assert_btn_state(ctx, char_win, true, true, "空魂器栏")

	var vessels := _setup_vessels(ctx, equip_grid, bag_page, template)
	if vessels.size() < 3:
		_cleanup(ui, equip_grid, bag_page)
		await tree.process_frame
		return
	await tree.process_frame
	_assert_btn_state(ctx, char_win, false, true, "装备两盏未打开魂器")

	var lamp_a := vessels[0]
	var lamp_b := vessels[1]
	var bag_lamp := vessels[2]
	Inventory.sig_item_activated.emit(bag_lamp)
	await tree.process_frame
	var win_bag := ui.get_vessel_window(bag_lamp)
	ctx.check(win_bag != null and win_bag.visible, "仓库未装备魂器应能正常打开")
	_assert_btn_state(ctx, char_win, false, true, "打开仓库魂器不影响人物按钮")

	char_win = await _check_partial_and_reopen(ctx, ui, tree, lamp_a)
	if char_win != null:
		await _check_open_and_close_all(
				ctx, ui, char_win, [lamp_a, lamp_b, bag_lamp]
		)

	_cleanup(ui, equip_grid, bag_page)
	await tree.process_frame


static func _setup_vessels(
		ctx: ScenarioContext,
		equip_grid: ContainerData,
		bag_page: ContainerData,
		template: SoulVesselData
) -> Array[SoulVesselData]:
	ctx.check(Inventory.inventory_service.add_template(equip_grid, template), "应装备第一盏魂器")
	ctx.check(Inventory.inventory_service.add_template(equip_grid, template), "应装备第二盏魂器")
	ctx.check(Inventory.inventory_service.add_template(bag_page, template), "应向仓库放入第三盏魂器")
	var equipped := Equipment.equipped_vessels()
	ctx.equal(equipped.size(), 2, "装备栏应有 2 盏魂器")
	if equipped.size() < 2 or bag_page.items.is_empty():
		return []
	var bag_lamp := bag_page.items[0] as SoulVesselData
	if bag_lamp == null:
		return []
	return [equipped[0], equipped[1], bag_lamp]


static func _check_partial_and_reopen(
		ctx: ScenarioContext,
		ui: GameUI,
		tree: SceneTree,
		lamp_a: SoulVesselData
) -> CharacterWindow:
	Inventory.sig_item_activated.emit(lamp_a)
	await tree.process_frame
	var char_win := ui.get_panel(&"character") as CharacterWindow
	_assert_btn_state(ctx, char_win, false, false, "仅打开一盏已装备魂器")

	ui.close_panel(&"character")
	await tree.process_frame
	ui.open_panel(&"character")
	await tree.process_frame
	char_win = ui.get_panel(&"character") as CharacterWindow
	ctx.check(char_win != null, "重开人物窗口后应成功获取实例")
	if char_win != null:
		_assert_btn_state(ctx, char_win, false, false, "重开人物窗口初始状态")
	return char_win


static func _check_open_and_close_all(
		ctx: ScenarioContext,
		ui: GameUI,
		char_win: CharacterWindow,
		vessels: Array[SoulVesselData]
) -> void:
	var tree := ui.get_tree()
	var lamp_a := vessels[0]
	var lamp_b := vessels[1]
	var bag_lamp := vessels[2]
	var win_a_before := ui.get_vessel_window(lamp_a)

	char_win.open_all_vessels_button.pressed.emit()
	await tree.process_frame
	var win_a := ui.get_vessel_window(lamp_a)
	var win_b := ui.get_vessel_window(lamp_b)
	ctx.equal(win_a, win_a_before, "全部打开应复用已打开的魂器窗口")
	ctx.check(win_a != null and win_a.visible, "全部打开后第一盏魂器窗口应可见")
	ctx.check(win_b != null and win_b.visible, "全部打开后第二盏魂器窗口应可见")
	if win_a != null and win_b != null:
		ctx.check(
				not win_a.get_global_rect().intersects(win_b.get_global_rect()),
				"全部打开的两个魂器窗口不应重叠"
		)
	_assert_btn_state(ctx, char_win, true, false, "全部打开后")

	char_win.close_all_vessels_button.pressed.emit()
	await tree.process_frame
	ctx.check(ui.get_vessel_window(lamp_a) == null, "全部关闭后第一盏魂器窗口应关闭销毁")
	ctx.check(ui.get_vessel_window(lamp_b) == null, "全部关闭后第二盏魂器窗口应关闭销毁")
	var win_bag := ui.get_vessel_window(bag_lamp)
	ctx.check(win_bag != null and win_bag.visible, "全部关闭不应关闭仓库中的未装备魂器窗口")
	_assert_btn_state(ctx, char_win, false, true, "全部关闭后")


static func _assert_btn_state(
		ctx: ScenarioContext,
		char_win: CharacterWindow,
		open_disabled: bool,
		close_disabled: bool,
		stage: String
) -> void:
	ctx.equal(
			char_win.open_all_vessels_button.disabled,
			open_disabled,
			"%s时全部打开按钮禁用状态不符" % stage
	)
	ctx.equal(
			char_win.close_all_vessels_button.disabled,
			close_disabled,
			"%s时全部关闭按钮禁用状态不符" % stage
	)


static func _cleanup(
		ui: GameUI,
		equip_grid: ContainerData,
		bag_page: ContainerData
) -> void:
	ui.close_all_panels()
	equip_grid.clear()
	bag_page.clear()
	Inventory.sig_inv_refresh.emit()
