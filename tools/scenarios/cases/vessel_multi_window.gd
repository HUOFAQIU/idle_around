extends ScenarioCase

const GAME_UI_SCENE: PackedScene = preload("res://main/control.tscn")


func case_name() -> StringName:
	return &"vessel_multi_window"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		ctx.check(false, "无法获取 SceneTree.root")
		return

	await tree.process_frame
	var ui := GAME_UI_SCENE.instantiate() as GameUI
	if ui == null:
		ctx.check(false, "无法实例化 res://main/control.tscn")
		return
	var host := SubViewport.new()
	host.size = Vector2i(1600, 960)
	host.add_child(ui)
	tree.root.add_child(host)
	await tree.process_frame

	var template := ContentDB.get_vessel(&"mei_you_deng_vessel")
	if template == null:
		ctx.check(false, "找不到魂器模板 mei_you_deng_vessel")
		host.get_parent().remove_child(host)
		host.queue_free()
		await tree.process_frame
		return

	var lamp_a := template.make_instance() as SoulVesselData
	var lamp_b := template.make_instance() as SoulVesselData
	var container_a := lamp_a.ensure_contents().container_name
	var container_b := lamp_b.ensure_contents().container_name

	Inventory.sig_item_activated.emit(lamp_a)
	Inventory.sig_item_activated.emit(lamp_b)

	var win_a := ui.get_vessel_window(lamp_a) as SoulVesselWindow
	var win_b := ui.get_vessel_window(lamp_b) as SoulVesselWindow
	_check_open_windows(ctx, lamp_a, lamp_b, win_a, win_b)

	ctx.check(Inventory.opened_containers.has(container_a), "第一盏煤油灯容器应进入 opened_containers")
	ctx.check(Inventory.opened_containers.has(container_b), "第二盏煤油灯容器应进入 opened_containers")

	var orig_pos_a := win_a.position if win_a != null else Vector2.ZERO

	Inventory.sig_item_activated.emit(lamp_a)
	ctx.equal(ui.get_vessel_window(lamp_a), win_a, "重复激活同一煤油灯应复用原窗口")
	ctx.equal(_count_vessel_windows(ui), 2, "重复激活后魂器窗口总数仍应为 2")
	ctx.equal(ui.panel_manager.get_active(), win_a, "重复激活同一煤油灯应将其置顶激活")

	Inventory.sig_item_disposed.emit(lamp_a)
	await tree.process_frame
	ctx.check(ui.get_vessel_window(lamp_a) == null, "移除第一盏煤油灯后其窗口应关闭并销毁")
	ctx.check(is_instance_valid(win_b) and win_b.visible, "移除第一盏煤油灯不应影响第二盏煤油灯窗口")
	ctx.check(not Inventory.opened_containers.has(container_a), "移除第一盏煤油灯后其容器应移出 opened_containers")
	ctx.check(Inventory.opened_containers.has(container_b), "第二盏煤油灯容器仍应在 opened_containers 中")

	_check_reopened_window(ctx, ui, lamp_a, win_b, orig_pos_a)

	ui.close_all_panels()
	await tree.process_frame
	ctx.check(ui.get_vessel_window(lamp_a) == null, "close_all_panels 后第一窗口应销毁")
	ctx.check(ui.get_vessel_window(lamp_b) == null, "close_all_panels 后第二窗口应销毁")
	ctx.check(not Inventory.opened_containers.has(container_a), "close_all_panels 后第一容器应移出 opened_containers")
	ctx.check(not Inventory.opened_containers.has(container_b), "close_all_panels 后第二容器应移出 opened_containers")

	await _test_vessel_links(ctx, ui, tree, template)
	await VesselLinkChecks.test_link_port_rules(ctx, ui, tree, template)
	await _check_cross_window(ctx, ui, tree, template)
	VesselPlacementChecks.test_vessel_placement(ctx)
	await VesselBatchChecks.test_character_vessel_batch_buttons(ctx, ui, tree, template)

	host.get_parent().remove_child(host)
	host.queue_free()
	await tree.process_frame


func _click_cell(view: InventoryView, cell: Vector2i = Vector2i.ZERO) -> void:
	view.refresh()
	view.handle_grid_click(cell, Vector2i.ZERO, view.base_size)


func _check_cross_window(
		ctx: ScenarioContext, ui: GameUI, tree: SceneTree, template: SoulVesselData
) -> void:
	ui.open_panel(&"inventory")
	ui.open_panel(&"character")
	await tree.process_frame
	var bag := ui.get_panel(&"inventory") as InventoryWindow
	var equipment := (ui.get_panel(&"character") as CharacterWindow).vessel_grid
	var grid := Equipment.vessel_grid()
	var last := Warehouse.PAGE_COUNT - 1
	var page := Warehouse.get_page_container(last)
	if not page.items.is_empty() or not grid.items.is_empty() or Inventory.has_moving_item():
		ctx.check(false, "跨窗口测试需要空的末页、魂器栏和手持位")
		ui.close_all_panels()
		return
	var lamp := template.make_instance() as SoulVesselData
	var other := template.make_instance() as SoulVesselData
	var soul := ContentDB.get_soul(&"bing_cha_ji_soul").make_instance()
	bag.set_page(last)
	page.add_item(lamp)
	_click_cell(bag.inventory_view)
	_check_close_source(ctx, ui, bag, lamp)
	_click_cell(equipment)
	ctx.check(grid.has_item(lamp), "仓库装备到角色栏")
	var right := Vector2i(2, 0)
	_click_cell(equipment)
	_click_cell(equipment, right)
	ctx.equal(grid.find_item_data_by_grid(right), lamp, "角色栏内调位")
	ui.open_panel(&"inventory")
	bag = ui.get_panel(&"inventory") as InventoryWindow
	bag.set_page(last)
	page.add_item(soul)
	page.add_item(other)
	ctx.check(Inventory.inventory_service.use_item_in(grid, right), "使用角色栏魂器打开窗口")
	ctx.check(Inventory.inventory_service.use_item_in(page, right), "使用仓库魂器打开窗口")
	var a := ui.get_vessel_window(lamp) as SoulVesselWindow
	var b := ui.get_vessel_window(other) as SoulVesselWindow
	_click_cell(bag.inventory_view)
	_click_cell(a.inventory_view)
	ctx.check(lamp.contents.has_item(soul), "仓库装入魂灵")
	_click_cell(a.inventory_view)
	_click_cell(equipment)
	ctx.equal(Inventory.drag_controller.moving_item, soul, "角色栏拒绝魂灵")
	_click_cell(b.inventory_view)
	ctx.check(other.contents.has_item(soul) and lamp.contents.items.is_empty(), "跨魂器移动")
	_click_cell(b.inventory_view)
	_click_cell(bag.inventory_view)
	ctx.check(page.has_item(soul) and other.contents.items.is_empty(), "魂灵取回仓库")
	_click_cell(bag.inventory_view)
	_click_cell(a.inventory_view)
	_check_inner_swap(ctx, a, b, soul)
	_click_cell(equipment, right)
	_click_cell(b.inventory_view)
	ctx.equal(Inventory.drag_controller.moving_item, lamp, "魂器内部拒绝另一魂器")
	_click_cell(bag.inventory_view)
	ctx.check(page.has_item(lamp) and grid.items.is_empty(), "卸下魂器回仓库")
	ctx.check(ui.get_vessel_window(lamp) == a and a.get_vessel() == lamp, "卸下后窗口仍绑定原实例")
	ctx.check(lamp.contents.has_item(soul) and not Inventory.has_moving_item(), "卸下保留嵌套魂灵")
	_check_shortcuts(ctx, bag, equipment, lamp)
	ui.close_all_panels()
	page.clear()
	grid.clear()
	await tree.process_frame


func _check_shortcuts(
		ctx: ScenarioContext, bag: InventoryWindow, equipment: InventoryView, lamp: SoulVesselData
) -> void:
	var grid := Equipment.vessel_grid()
	var page := Warehouse.get_page_container(bag.get_page())
	_shift_click(bag.inventory_view)
	ctx.check(grid.has_item(lamp) and not Inventory.has_moving_item(), "Shift 左键快捷装备")
	_shift_click(equipment)
	ctx.check(page.has_item(lamp) and not Inventory.has_moving_item(), "Shift 左键卸回打开的仓库页")
	Inventory.drag_controller.begin_detached(ItemData.new(), Vector2i.ZERO, 48)
	bag.show_stones_page()
	ctx.check(not bag._stone_button.button_pressed, "不可取消拖拽切修饰石页失败时恢复按钮选中态")
	Inventory.drag_controller.finish()


func _shift_click(view: InventoryView) -> void:
	view.refresh()
	var event := InputEventMouseButton.new()
	event.pressed = true
	event.button_index = MOUSE_BUTTON_LEFT
	event.shift_pressed = true
	event.position = Vector2(5, 5)
	view._gui_input(event)


func _check_close_source(
		ctx: ScenarioContext, ui: GameUI, bag: InventoryWindow, lamp: SoulVesselData
) -> void:
	bag.set_page(Warehouse.PAGE_COUNT - 2)
	ui.close_panel(&"inventory")
	var doc := {}
	ContainerSaveParticipant.new().collect_into(doc)
	ctx.equal(Warehouse.find_item_page(lamp), -1, "切页关窗后仓库无重复实例")
	ctx.equal(Inventory.drag_controller.moving_item, lamp, "切页关窗保留手持")
	ctx.equal(doc[SaveDocument.KEY_DETACHED].size(), 1, "保存时只有一件手持物")


func _check_inner_swap(
		ctx: ScenarioContext, a: SoulVesselWindow, b: SoulVesselWindow, soul: ItemData
) -> void:
	var second := ContentDB.get_soul(&"bing_cha_ji_soul").make_instance()
	var first_bag := a.get_vessel().contents
	var second_bag := b.get_vessel().contents
	second_bag.add_item(second)
	_click_cell(b.inventory_view)
	_click_cell(a.inventory_view)
	ctx.check(first_bag.has_item(second) and Inventory.drag_controller.moving_item == soul, "跨魂器交换")
	_click_cell(a.inventory_view, Inventory.drag_controller.moving_item_offset)
	_click_cell(b.inventory_view, Inventory.drag_controller.moving_item_offset)
	ctx.check(first_bag.has_item(soul) and second_bag.has_item(second), "连续交换后保留两个实例")
	_click_cell(a.inventory_view)
	_click_cell(a.inventory_view, Vector2i(2, 0))
	ctx.equal(first_bag.find_item_data_by_grid(Vector2i(2, 0)), soul, "魂器内调位")


func _check_reopened_window(
		ctx: ScenarioContext,
		ui: GameUI,
		lamp_a: SoulVesselData,
		win_b: SoulVesselWindow,
		orig_pos_a: Vector2
) -> void:
	Inventory.sig_item_activated.emit(lamp_a)
	var win_a_reopened := ui.get_vessel_window(lamp_a) as SoulVesselWindow
	ctx.check(win_a_reopened != null and win_a_reopened.visible, "重新激活第一盏煤油灯应再次打开窗口")
	if win_a_reopened != null and win_b != null:
		ctx.equal(win_a_reopened.position, orig_pos_a, "空出首个槽位后新开窗口应回到原错开基准位")
		ctx.check(
				win_a_reopened.position != win_b.position,
				"重新打开的窗口位置不应与第二窗口重叠（reopened=%s, b=%s）" % [win_a_reopened.position, win_b.position]
		)


func _check_open_windows(
		ctx: ScenarioContext,
		lamp_a: SoulVesselData,
		lamp_b: SoulVesselData,
		win_a: SoulVesselWindow,
		win_b: SoulVesselWindow
) -> void:
	ctx.check(win_a != null and win_a.visible, "第一盏煤油灯应打开可见魂器窗口")
	ctx.check(win_b != null and win_b.visible, "第二盏煤油灯应打开可见魂器窗口")
	ctx.check(win_a != null and win_b != null and win_a != win_b, "两盏煤油灯应各自打开独立窗口")

	if win_a != null and win_b != null:
		ctx.check(win_a.get_vessel() == lamp_a, "第一窗口应绑定第一盏煤油灯")
		ctx.check(win_b.get_vessel() == lamp_b, "第二窗口应绑定第二盏煤油灯")
		ctx.check(
				win_a.position != win_b.position,
				"两个煤油灯窗口位置应错开（a=%s, b=%s, size_a=%s, vis_rect=%s）" % [win_a.position, win_b.position, win_a.size, win_a.get_viewport().get_visible_rect().size]
		)


func _test_vessel_links(
		ctx: ScenarioContext,
		ui: GameUI,
		tree: SceneTree,
		template: SoulVesselData
) -> void:
	var link_layer := ui.get_node_or_null("VesselLinkLayer") as VesselLinkLayer
	ctx.check(link_layer != null, "GameUI 应包含 VesselLinkLayer 节点")
	if link_layer == null:
		return
	ctx.equal(link_layer.get_index(), 0, "VesselLinkLayer 应位于底层（index 0）")
	ctx.equal(link_layer.mouse_filter, Control.MOUSE_FILTER_IGNORE, "VesselLinkLayer 应忽略鼠标事件")

	ui.open_panel(&"character")
	await tree.process_frame

	var equip_container := Equipment.vessel_grid()
	ctx.check(equip_container != null, "打开人物窗口后应已注册魂器网格容器")
	if equip_container == null:
		return
	equip_container.clear()
	Inventory.sig_inv_refresh.emit()
	await tree.process_frame

	ctx.check(Inventory.inventory_service.add_template(equip_container, template), "应能向魂器网格添加第一盏煤油灯")
	ctx.check(Inventory.inventory_service.add_template(equip_container, template), "应能向魂器网格添加第二盏煤油灯")
	await tree.process_frame

	var equipped := Equipment.equipped_vessels()
	ctx.equal(equipped.size(), 2, "魂器网格应包含 2 盏已装备煤油灯")
	if equipped.size() < 2:
		equip_container.clear()
		ui.close_all_panels()
		await tree.process_frame
		return

	var lamp_a := equipped[0]
	var lamp_b := equipped[1]
	Inventory.sig_item_activated.emit(lamp_a)
	Inventory.sig_item_activated.emit(lamp_b)
	await tree.process_frame

	var char_win := ui.get_panel(&"character") as CharacterWindow
	var win_a := ui.get_vessel_window(lamp_a)
	var win_b := ui.get_vessel_window(lamp_b)
	_check_window_positions(ctx, char_win, win_a, win_b)
	_check_initial_links(ctx, ui, link_layer, lamp_a, lamp_b)

	await _check_focus_and_move(ctx, tree, link_layer, lamp_a, win_a)

	await _check_panel_visibility(ctx, ui, tree, link_layer)

	var grids_a := equip_container.find_grids_by_item_data(lamp_a)
	ctx.check(not grids_a.is_empty(), "第一盏煤油灯应在魂器网格中占据格子")
	if not grids_a.is_empty():
		var anchor_a := ContainerData.anchor_of(grids_a)
		ctx.check(
				Inventory.drag_controller.pick_from_container(equip_container, anchor_a, Vector2i.ZERO, 32),
				"应能拿起魂器网格中的第一盏煤油灯"
		)
		await tree.process_frame
		ctx.check(ui.should_lock_passthrough(), "拖拽拿起魂器期间应锁定整窗穿透")
		ctx.check(ui.get_vessel_window(lamp_a) == win_a and win_a.visible, "拖拽拿起魂器时窗口不应关闭")
		ctx.equal(link_layer.get_links().size(), 2, "拖拽拿起魂器时两条连线均应保持显示")
		var dragged_link_a := VesselLinkChecks.find_link_for(link_layer.get_links(), lamp_a)
		ctx.check(dragged_link_a != null and dragged_link_a.highlighted, "拖拽中的魂器连线应自动高亮")
		ctx.check(VesselLinkChecks.find_link_for(link_layer.get_links(), lamp_b) != null, "拖拽第一盏煤油灯时应保留第二盏连线")

		await _check_drag_motion(ctx, ui, link_layer, lamp_a, win_a)

		await _check_disposal(ctx, ui, equip_container, lamp_a, lamp_b)

	Inventory.item_focus_service.item_lose_focus()
	ui.close_all_panels()
	equip_container.clear()
	Inventory.sig_inv_refresh.emit()
	await tree.process_frame


func _check_initial_links(
		ctx: ScenarioContext,
		ui: GameUI,
		link_layer: VesselLinkLayer,
		lamp_a: SoulVesselData,
		lamp_b: SoulVesselData
) -> void:
	var links := link_layer.get_links()
	ctx.equal(links.size(), 2, "打开两个已装备煤油灯窗口后应生成 2 条连线")
	var link_a := VesselLinkChecks.find_link_for(links, lamp_a)
	var link_b := VesselLinkChecks.find_link_for(links, lamp_b)
	ctx.check(link_a != null, "应存在第一盏煤油灯连线")
	ctx.check(link_b != null, "应存在第二盏煤油灯连线")
	_check_link_geometry(ctx, ui, link_layer, link_a, link_b)


func _check_panel_visibility(
		ctx: ScenarioContext,
		ui: GameUI,
		tree: SceneTree,
		link_layer: VesselLinkLayer
) -> void:
	ui.close_panel(&"character")
	await tree.process_frame
	ctx.equal(link_layer.get_links().size(), 0, "隐藏人物窗口后连线应自动隐藏")

	ui.open_panel(&"character")
	await tree.process_frame
	ctx.equal(link_layer.get_links().size(), 2, "重新打开人物窗口后两条连线应恢复")


func _check_window_positions(
		ctx: ScenarioContext,
		char_win: CharacterWindow,
		win_a: SoulVesselWindow,
		win_b: SoulVesselWindow
) -> void:
	if char_win != null and win_a != null:
		ctx.check(
				is_equal_approx(
						win_a.position.y, char_win.position.y + char_win.size.y + VesselWindowPlacement.GAP
				),
				"从人物窗口打开的首个魂器窗口应落在其下方 44px 处（a_y=%.1f, want=%.1f）"
				% [win_a.position.y, char_win.position.y + char_win.size.y + VesselWindowPlacement.GAP]
		)
	if win_a != null and win_b != null:
		ctx.check(
				not win_a.get_global_rect().intersects(win_b.get_global_rect()),
				"连续打开的两个魂器窗口不应重叠"
		)


func _check_link_geometry(
		ctx: ScenarioContext,
		ui: GameUI,
		link_layer: VesselLinkLayer,
		link_a: VesselLink,
		link_b: VesselLink
) -> void:
	if link_a != null and link_b != null:
		ctx.check(
				not link_a.start.is_equal_approx(link_b.start),
				"两盏煤油灯连线起点应各自对齐对应图标位置"
		)
		ctx.check(
				not link_a.end.is_equal_approx(link_b.end),
				"两盏煤油灯连线终点应各自对齐对应魂器窗口"
		)
		ctx.check(not link_a.highlighted, "未聚焦且未置顶的第一条连线不应高亮")
		ctx.check(link_b.highlighted, "后打开置顶的第二条连线应高亮")
		var link_polys := ui.get_passthrough_polygons()
		ctx.equal(link_polys.size(), 2, "两条连线应生成 2 个穿透多边形")
		var region := UiRegion.build(
				PackedVector2Array(),
				ui.get_passthrough_rects(),
				Vector2(28.0, 8.0),
				Rect2(0.0, 0.0, 1600.0, 960.0),
				link_polys
		)
		var mid_a := VesselLinkChecks.curve_midpoint(link_a, link_layer.global_position)
		var mid_b := VesselLinkChecks.curve_midpoint(link_b, link_layer.global_position)
		ctx.check(
				Geometry2D.is_point_in_polygon(mid_a, region),
				"第一条连线中点应落在窗口穿透区域内"
		)
		ctx.check(
				Geometry2D.is_point_in_polygon(mid_b, region),
				"第二条连线中点应落在窗口穿透区域内"
		)
		ctx.check(
				not Geometry2D.decompose_polygon_in_convex(region).is_empty(),
				"穿透多边形应能正常凸分解（无退化自相交）"
		)


func _check_focus_and_move(
		ctx: ScenarioContext,
		tree: SceneTree,
		link_layer: VesselLinkLayer,
		lamp_a: SoulVesselData,
		win_a: SoulVesselWindow
) -> void:
	var rev_before_hover := link_layer.get_revision()
	Inventory.item_focus_service.focus_item(lamp_a, ContainerIds.VESSEL_GRID)
	await tree.process_frame
	var link_a := VesselLinkChecks.find_link_for(link_layer.get_links(), lamp_a)
	ctx.check(link_a != null and link_a.highlighted, "悬停第一盏煤油灯时其连线应高亮")
	ctx.equal(link_layer.get_revision(), rev_before_hover, "纯高亮变化不应触发穿透多边形重建")

	Inventory.item_focus_service.item_lose_focus()
	await tree.process_frame
	await tree.process_frame
	link_a = VesselLinkChecks.find_link_for(link_layer.get_links(), lamp_a)
	ctx.check(link_a != null and not link_a.highlighted, "移开悬停后第一条连线应取消高亮")
	ctx.equal(link_layer.get_revision(), rev_before_hover, "取消高亮不应触发穿透多边形重建")

	if win_a != null and link_a != null:
		var rev_before := link_layer.get_revision()
		var end_before := link_a.end
		win_a.position += Vector2(60, 40)
		await tree.process_frame
		link_a = VesselLinkChecks.find_link_for(link_layer.get_links(), lamp_a)
		ctx.check(link_layer.get_revision() > rev_before, "移动魂器窗口后应事件驱动递增连线版本")
		ctx.check(link_a != null and not link_a.end.is_equal_approx(end_before), "移动魂器窗口后连线终点应自动更新")


func _check_drag_motion(
		ctx: ScenarioContext,
		ui: GameUI,
		link_layer: VesselLinkLayer,
		lamp_a: SoulVesselData,
		win_a: SoulVesselWindow
) -> void:
	var tree := ui.get_tree()

	var viewport := ui.get_viewport()
	var motion_1 := InputEventMouseMotion.new()
	motion_1.position = Vector2(500, 300)
	viewport.push_input(motion_1)
	await tree.process_frame
	var link_after_m1 := VesselLinkChecks.find_link_for(link_layer.get_links(), lamp_a)
	var rev_after_m1 := link_layer.get_revision()

	var motion_2 := InputEventMouseMotion.new()
	motion_2.position = Vector2(700, 420)
	viewport.push_input(motion_2)
	await tree.process_frame
	var link_after_m2 := VesselLinkChecks.find_link_for(link_layer.get_links(), lamp_a)
	ctx.check(link_layer.get_revision() > rev_after_m1, "拖动魂器移动时连线版本应实时递增")
	ctx.check(
			link_after_m1 != null
			and link_after_m2 != null
			and not link_after_m2.start.is_equal_approx(link_after_m1.start),
			"拖动魂器移动时连线起点应实时跟随魂器图标移动"
	)

	ctx.check(Inventory.drag_controller.cancel(), "应能取消拖拽放回魂器")
	await tree.process_frame
	ctx.check(not ui.should_lock_passthrough(), "取消拖拽放回后应释放整窗穿透锁定")
	ctx.check(ui.get_vessel_window(lamp_a) == win_a, "取消拖拽放回后应仍保持原窗口")
	ctx.equal(link_layer.get_links().size(), 2, "放回魂器后两条连线应自动恢复")
	var restored_link_a := VesselLinkChecks.find_link_for(link_layer.get_links(), lamp_a)
	ctx.check(restored_link_a != null and not restored_link_a.highlighted, "放回非置顶魂器后应取消拖拽高亮")
	ctx.check(
			restored_link_a != null
			and link_after_m2 != null
			and not restored_link_a.start.is_equal_approx(link_after_m2.start),
			"放回魂器后连线起点应回到人物窗口边缘"
	)


func _check_disposal(
		ctx: ScenarioContext,
		ui: GameUI,
		equip_container: ContainerData,
		lamp_a: SoulVesselData,
		lamp_b: SoulVesselData
) -> void:
	var tree := ui.get_tree()
	var link_layer := ui.get_node("VesselLinkLayer") as VesselLinkLayer
	var restore_grids := equip_container.find_grids_by_item_data(lamp_a)
	var restore_anchor := ContainerData.anchor_of(restore_grids)
	ctx.check(
			Inventory.drag_controller.pick_from_container(
					equip_container, restore_anchor, Vector2i.ZERO, 32
			),
			"应能再次拿起第一盏煤油灯"
	)
	ctx.check(Inventory.drag_controller.drop_to_world(), "丢弃销毁拿起的第一盏煤油灯应成功")
	await tree.process_frame
	ctx.check(ui.get_vessel_window(lamp_a) == null, "真正销毁第一盏煤油灯后其窗口应关闭并销毁")
	var links := link_layer.get_links()
	ctx.equal(links.size(), 1, "销毁第一盏煤油灯后应只剩 1 条连线")
	ctx.check(VesselLinkChecks.find_link_for(links, lamp_b) != null, "销毁第一盏后应保留第二盏煤油灯连线")


func _count_vessel_windows(ui: GameUI) -> int:
	var count: int = 0
	for child in ui.get_children():
		if child is SoulVesselWindow and not child.is_queued_for_deletion():
			count += 1
	return count
