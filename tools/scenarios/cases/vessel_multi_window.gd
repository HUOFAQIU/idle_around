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

	var template := ModLoader.get_vessel(&"mei_you_deng_vessel")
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

	GBIS.sig_item_activated.emit(lamp_a)
	GBIS.sig_item_activated.emit(lamp_b)

	var win_a := ui.get_vessel_window(lamp_a) as SoulVesselWindow
	var win_b := ui.get_vessel_window(lamp_b) as SoulVesselWindow
	_check_open_windows(ctx, lamp_a, lamp_b, win_a, win_b)

	ctx.check(GBIS.opened_containers.has(container_a), "第一盏煤油灯容器应进入 opened_containers")
	ctx.check(GBIS.opened_containers.has(container_b), "第二盏煤油灯容器应进入 opened_containers")

	var orig_pos_a := win_a.position if win_a != null else Vector2.ZERO

	GBIS.sig_item_activated.emit(lamp_a)
	ctx.equal(ui.get_vessel_window(lamp_a), win_a, "重复激活同一煤油灯应复用原窗口")
	ctx.equal(_count_vessel_windows(ui), 2, "重复激活后魂器窗口总数仍应为 2")
	ctx.equal(ui.panel_manager.get_active(), win_a, "重复激活同一煤油灯应将其置顶激活")

	GBIS.sig_item_disposed.emit(lamp_a)
	await tree.process_frame
	ctx.check(ui.get_vessel_window(lamp_a) == null, "移除第一盏煤油灯后其窗口应关闭并销毁")
	ctx.check(is_instance_valid(win_b) and win_b.visible, "移除第一盏煤油灯不应影响第二盏煤油灯窗口")
	ctx.check(not GBIS.opened_containers.has(container_a), "移除第一盏煤油灯后其容器应移出 opened_containers")
	ctx.check(GBIS.opened_containers.has(container_b), "第二盏煤油灯容器仍应在 opened_containers 中")

	_check_reopened_window(ctx, ui, lamp_a, win_b, orig_pos_a)

	ui.close_all_panels()
	await tree.process_frame
	ctx.check(ui.get_vessel_window(lamp_a) == null, "close_all_panels 后第一窗口应销毁")
	ctx.check(ui.get_vessel_window(lamp_b) == null, "close_all_panels 后第二窗口应销毁")
	ctx.check(not GBIS.opened_containers.has(container_a), "close_all_panels 后第一容器应移出 opened_containers")
	ctx.check(not GBIS.opened_containers.has(container_b), "close_all_panels 后第二容器应移出 opened_containers")

	await _test_vessel_links(ctx, ui, tree, template)
	await _test_link_port_rules(ctx, ui, tree, template)
	_test_vessel_placement(ctx)

	host.get_parent().remove_child(host)
	host.queue_free()
	await tree.process_frame


func _check_reopened_window(
		ctx: ScenarioContext,
		ui: GameUI,
		lamp_a: SoulVesselData,
		win_b: SoulVesselWindow,
		orig_pos_a: Vector2
) -> void:
	GBIS.sig_item_activated.emit(lamp_a)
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

	var equip_container := ContainerRepository.instance.get_container(ContainerIds.VESSEL_GRID)
	ctx.check(equip_container != null, "打开人物窗口后应已注册魂器网格容器")
	if equip_container == null:
		return
	equip_container.clear()
	GBIS.sig_inv_refresh.emit()
	await tree.process_frame

	ctx.check(GBIS.add_item(ContainerIds.VESSEL_GRID, template), "应能向魂器网格添加第一盏煤油灯")
	ctx.check(GBIS.add_item(ContainerIds.VESSEL_GRID, template), "应能向魂器网格添加第二盏煤油灯")
	await tree.process_frame

	var equipped := SoulVesselData.combat_vessels_in(equip_container)
	ctx.equal(equipped.size(), 2, "魂器网格应包含 2 盏已装备煤油灯")
	if equipped.size() < 2:
		equip_container.clear()
		ui.close_all_panels()
		await tree.process_frame
		return

	var lamp_a := equipped[0]
	var lamp_b := equipped[1]
	GBIS.sig_item_activated.emit(lamp_a)
	GBIS.sig_item_activated.emit(lamp_b)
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
				GBIS.moving_item_service.pick_from_container(equip_container, anchor_a, Vector2i.ZERO, 32),
				"应能拿起魂器网格中的第一盏煤油灯"
		)
		await tree.process_frame
		ctx.check(ui.should_lock_passthrough(), "拖拽拿起魂器期间应锁定整窗穿透")
		ctx.check(ui.get_vessel_window(lamp_a) == win_a and win_a.visible, "拖拽拿起魂器时窗口不应关闭")
		ctx.equal(link_layer.get_links().size(), 2, "拖拽拿起魂器时两条连线均应保持显示")
		var dragged_link_a := _find_link_for(link_layer.get_links(), lamp_a)
		ctx.check(dragged_link_a != null and dragged_link_a.highlighted, "拖拽中的魂器连线应自动高亮")
		ctx.check(_find_link_for(link_layer.get_links(), lamp_b) != null, "拖拽第一盏煤油灯时应保留第二盏连线")

		await _check_drag_motion(ctx, ui, link_layer, lamp_a, win_a)

		await _check_disposal(ctx, ui, equip_container, lamp_a, lamp_b)

	GBIS.item_focus_service.item_lose_focus()
	ui.close_all_panels()
	equip_container.clear()
	GBIS.sig_inv_refresh.emit()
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
	var link_a := _find_link_for(links, lamp_a)
	var link_b := _find_link_for(links, lamp_b)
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
		var mid_a := _curve_midpoint(link_a, link_layer.global_position)
		var mid_b := _curve_midpoint(link_b, link_layer.global_position)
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
	GBIS.item_focus_service.focus_item(lamp_a, ContainerIds.VESSEL_GRID)
	await tree.process_frame
	var link_a := _find_link_for(link_layer.get_links(), lamp_a)
	ctx.check(link_a != null and link_a.highlighted, "悬停第一盏煤油灯时其连线应高亮")
	ctx.equal(link_layer.get_revision(), rev_before_hover, "纯高亮变化不应触发穿透多边形重建")

	GBIS.item_focus_service.item_lose_focus()
	await tree.process_frame
	await tree.process_frame
	link_a = _find_link_for(link_layer.get_links(), lamp_a)
	ctx.check(link_a != null and not link_a.highlighted, "移开悬停后第一条连线应取消高亮")
	ctx.equal(link_layer.get_revision(), rev_before_hover, "取消高亮不应触发穿透多边形重建")

	if win_a != null and link_a != null:
		var rev_before := link_layer.get_revision()
		var end_before := link_a.end
		win_a.position += Vector2(60, 40)
		await tree.process_frame
		link_a = _find_link_for(link_layer.get_links(), lamp_a)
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
	var link_after_m1 := _find_link_for(link_layer.get_links(), lamp_a)
	var rev_after_m1 := link_layer.get_revision()

	var motion_2 := InputEventMouseMotion.new()
	motion_2.position = Vector2(700, 420)
	viewport.push_input(motion_2)
	await tree.process_frame
	var link_after_m2 := _find_link_for(link_layer.get_links(), lamp_a)
	ctx.check(link_layer.get_revision() > rev_after_m1, "拖动魂器移动时连线版本应实时递增")
	ctx.check(
			link_after_m1 != null
			and link_after_m2 != null
			and not link_after_m2.start.is_equal_approx(link_after_m1.start),
			"拖动魂器移动时连线起点应实时跟随魂器图标移动"
	)

	ctx.check(GBIS.moving_item_service.cancel(), "应能取消拖拽放回魂器")
	await tree.process_frame
	ctx.check(not ui.should_lock_passthrough(), "取消拖拽放回后应释放整窗穿透锁定")
	ctx.check(ui.get_vessel_window(lamp_a) == win_a, "取消拖拽放回后应仍保持原窗口")
	ctx.equal(link_layer.get_links().size(), 2, "放回魂器后两条连线应自动恢复")
	var restored_link_a := _find_link_for(link_layer.get_links(), lamp_a)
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
			GBIS.moving_item_service.pick_from_container(
					equip_container, restore_anchor, Vector2i.ZERO, 32
			),
			"应能再次拿起第一盏煤油灯"
	)
	ctx.check(GBIS.moving_item_service.drop_to_world(), "丢弃销毁拿起的第一盏煤油灯应成功")
	await tree.process_frame
	ctx.check(ui.get_vessel_window(lamp_a) == null, "真正销毁第一盏煤油灯后其窗口应关闭并销毁")
	var links := link_layer.get_links()
	ctx.equal(links.size(), 1, "销毁第一盏煤油灯后应只剩 1 条连线")
	ctx.check(_find_link_for(links, lamp_b) != null, "销毁第一盏后应保留第二盏煤油灯连线")


func _test_link_port_rules(
		ctx: ScenarioContext,
		ui: GameUI,
		tree: SceneTree,
		template: SoulVesselData
) -> void:
	ui.open_panel(&"character")
	ui.open_panel(&"inventory")
	await tree.process_frame

	var char_win := ui.get_panel(&"character") as CharacterWindow
	var inv_win := ui.get_panel(&"inventory") as InventoryWindow
	var item_win := ui.get_node_or_null("DragLayer/ItemWindow") as ItemWindow
	_check_panel_ports(ctx, char_win, inv_win, item_win)

	var equip_container := ContainerRepository.instance.get_container(ContainerIds.VESSEL_GRID)
	if equip_container == null or char_win == null:
		ui.close_all_panels()
		await tree.process_frame
		return
	equip_container.clear()
	GBIS.sig_inv_refresh.emit()
	await tree.process_frame

	ctx.check(GBIS.add_item(ContainerIds.VESSEL_GRID, template), "端口测试应能添加煤油灯")
	await tree.process_frame
	var equipped := SoulVesselData.combat_vessels_in(equip_container)
	ctx.equal(equipped.size(), 1, "端口测试魂器网格应有 1 盏煤油灯")
	if equipped.size() == 1:
		var lamp := equipped[0]
		GBIS.sig_item_activated.emit(lamp)
		await tree.process_frame
		var vessel_win := ui.get_vessel_window(lamp)
		ctx.check(vessel_win != null, "端口测试应打开魂器窗口")
		if vessel_win != null:
			ctx.equal(vessel_win.input_ports, LinkPorts.TOP, "魂器窗口应仅开放上方 input 端口")
			ctx.equal(vessel_win.output_ports, LinkPorts.NONE, "魂器窗口应无任何 output 端口")

			char_win.position = Vector2(520, 120)
			vessel_win.position = Vector2(120, 140)
			await tree.process_frame

			var link_layer := ui.get_node_or_null("VesselLinkLayer") as VesselLinkLayer
			_check_character_link(ctx, link_layer, char_win, vessel_win, lamp)

			var grids := equip_container.find_grids_by_item_data(lamp)
			if not grids.is_empty() and item_win != null and link_layer != null:
				await _check_drag_ports(ctx, ui, vessel_win, lamp, equip_container)

		var inv_rect := Rect2(400, 400, 200, 200)
		var inv_item_rect := Rect2(484, 484, 32, 32)
		var inv_out := LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM
		var vessel_in := LinkPorts.TOP

		var left_target := Rect2(100, 440, 180, 120)
		var right_target := Rect2(720, 440, 180, 120)
		var bottom_target := Rect2(410, 720, 180, 120)
		_check_horizontal_ports(ctx, inv_rect, inv_item_rect, left_target, right_target)

		_check_vertical_ports(ctx, inv_rect, inv_item_rect, bottom_target)

		_check_edge_items(ctx, inv_rect, left_target, right_target)

		_check_drag_directions(ctx, left_target, right_target, bottom_target)

		_check_reverse_links(ctx, inv_rect)

		_check_loop_links(ctx, vessel_in)

		_check_character_blend(ctx, vessel_in)

		_check_orthogonal_links(ctx, inv_out, vessel_in)

		_check_disabled_ports(ctx, inv_rect, inv_item_rect, bottom_target)

	ui.close_all_panels()
	equip_container.clear()
	GBIS.sig_inv_refresh.emit()
	await tree.process_frame


func _check_panel_ports(
		ctx: ScenarioContext,
		char_win: CharacterWindow,
		inv_win: InventoryWindow,
		item_win: ItemWindow
) -> void:
	ctx.check(char_win != null, "人物窗口应存在")
	ctx.check(inv_win != null, "仓库窗口应存在")
	ctx.check(item_win != null, "拖拽悬浮窗 ItemWindow 应存在")
	if char_win != null:
		ctx.equal(char_win.input_ports, LinkPorts.NONE, "人物窗口应无任何 input 端口")
		ctx.equal(char_win.output_ports, LinkPorts.BOTTOM, "人物窗口应仅开放下方 output 端口")
	if inv_win != null:
		ctx.equal(inv_win.input_ports, LinkPorts.NONE, "仓库窗口应无任何 input 端口")
		ctx.equal(
				inv_win.output_ports,
				LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM,
				"仓库窗口应仅开放左/右/下 output 端口"
		)
	if item_win != null:
		ctx.equal(
				item_win.output_ports,
				LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM,
				"拖拽图标应仅开放左/右/下 output 端口"
		)


func _check_character_link(
		ctx: ScenarioContext,
		link_layer: VesselLinkLayer,
		char_win: CharacterWindow,
		vessel_win: SoulVesselWindow,
		lamp: SoulVesselData
) -> void:
	var links := link_layer.get_links() if link_layer != null else ([] as Array[VesselLink])
	var link := _find_link_for(links, lamp)
	ctx.check(link != null, "人物窗口左侧的魂器窗口仍应生成连线")
	if link != null:
		var origin := link_layer.global_position
		var char_rect := char_win.get_global_rect()
		var vessel_rect := vessel_win.get_global_rect()
		ctx.equal(link.start_normal, Vector2.DOWN, "魂器窗口在人物窗口左侧时连线起点法线仍应朝下")
		ctx.equal(link.end_normal, Vector2.UP, "魂器窗口在人物窗口左侧时连线终点法线仍应朝上")
		ctx.check(
				is_equal_approx(link.start.y + origin.y, char_rect.end.y),
				"连线起点应落在人物窗口底边"
		)
		ctx.check(
				(link.end + origin).is_equal_approx(
						Vector2(vessel_rect.get_center().x, vessel_rect.position.y)
				),
				"连线终点应落在魂器窗口顶边正中"
		)


func _check_drag_ports(
		ctx: ScenarioContext,
		ui: GameUI,
		vessel_win: SoulVesselWindow,
		lamp: SoulVesselData,
		equip_container: ContainerData
) -> void:
	var tree := ui.get_tree()
	var link_layer := ui.get_node("VesselLinkLayer") as VesselLinkLayer
	var grids := equip_container.find_grids_by_item_data(lamp)
	var anchor_grid := ContainerData.anchor_of(grids)
	ctx.check(
			GBIS.moving_item_service.pick_from_container(
					equip_container, anchor_grid, Vector2i.ZERO, 32
			),
			"端口测试应能拿起魂器图标"
	)
	await tree.process_frame
	var viewport := ui.get_viewport()
	var below_pos := Vector2(
			vessel_win.get_global_rect().get_center().x,
			vessel_win.get_global_rect().end.y + 120.0
	)
	var motion := InputEventMouseMotion.new()
	motion.position = below_pos
	viewport.push_input(motion)
	await tree.process_frame
	var drag_link := _find_link_for(link_layer.get_links(), lamp)
	ctx.check(drag_link != null, "拖拽至魂器窗口正下方时应保持连线")
	if drag_link != null:
		ctx.check(drag_link.start_normal != Vector2.UP, "拖拽图标未开放上 output 时起点法线不应朝上")
		ctx.equal(drag_link.end_normal, Vector2.UP, "拖拽图标连向魂器窗口时终点法线应朝上")
	GBIS.moving_item_service.cancel()
	await tree.process_frame


func _check_horizontal_ports(
		ctx: ScenarioContext,
		inv_rect: Rect2,
		inv_item_rect: Rect2,
		left_target: Rect2,
		right_target: Rect2
) -> void:
	var inv_out := LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM
	var vessel_in := LinkPorts.TOP
	var left_link := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(inv_item_rect, inv_rect, inv_out),
			left_target,
			vessel_in
	)
	ctx.check(
			left_link != null
			and left_link.start_normal == Vector2.LEFT
			and left_link.end_normal == Vector2.UP,
			"仓库左侧魂器应从左 output 连向上 input"
	)
	if left_link != null:
		ctx.check(
				left_link.end.is_equal_approx(Vector2(left_target.get_center().x, left_target.position.y)),
				"左侧魂器连线终点应在顶边正中"
		)

	var right_link := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(inv_item_rect, inv_rect, inv_out),
			right_target,
			vessel_in
	)
	ctx.check(
			right_link != null
			and right_link.start_normal == Vector2.RIGHT
			and right_link.end_normal == Vector2.UP,
			"仓库右侧魂器应从右 output 连向上 input"
	)
	if right_link != null:
		ctx.check(
				right_link.end.is_equal_approx(Vector2(right_target.get_center().x, right_target.position.y)),
				"右侧魂器连线终点应在顶边正中"
		)


func _check_vertical_ports(
		ctx: ScenarioContext,
		inv_rect: Rect2,
		inv_item_rect: Rect2,
		bottom_target: Rect2
) -> void:
	var inv_out := LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM
	var vessel_in := LinkPorts.TOP
	var bottom_link := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(inv_item_rect, inv_rect, inv_out),
			bottom_target,
			vessel_in
	)
	ctx.check(
			bottom_link != null
			and bottom_link.start_normal == Vector2.DOWN
			and bottom_link.end_normal == Vector2.UP,
			"仓库下方魂器应从下 output 连向上 input"
	)
	if bottom_link != null:
		ctx.check(
				bottom_link.end.is_equal_approx(
						Vector2(bottom_target.get_center().x, bottom_target.position.y)
				),
				"下方魂器连线终点应在顶边正中"
		)

	var top_target := Rect2(410, 120, 180, 120)
	var top_link := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(inv_item_rect, inv_rect, inv_out),
			top_target,
			vessel_in
	)
	ctx.check(
			top_link != null and top_link.start_normal != Vector2.UP and top_link.end_normal == Vector2.UP,
			"仓库上方魂器绝不应从仓库上 edge 出发"
	)
	if top_link != null:
		_check_smooth_link(ctx, top_link, "仓库正上方魂器反向绕回")


func _check_edge_items(
		ctx: ScenarioContext,
		inv_rect: Rect2,
		left_target: Rect2,
		right_target: Rect2
) -> void:
	var inv_out := LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM
	var vessel_in := LinkPorts.TOP
	var left_item := Rect2(400, 484, 32, 32)
	var from_left := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(left_item, inv_rect, inv_out),
			right_target,
			vessel_in
	)
	ctx.check(from_left != null and from_left.start_normal == Vector2.LEFT, "贴左侧魂器连向右侧窗口应从左边出发")
	if from_left != null:
		ctx.check(is_equal_approx(from_left.start.x, inv_rect.position.x), "贴左侧魂器起点应在仓库左边")
		ctx.check(
				from_left.end.is_equal_approx(Vector2(right_target.get_center().x, right_target.position.y)),
				"贴左侧魂器终点应在右侧窗口顶边正中"
		)
		_check_smooth_link(ctx, from_left, "仓库左侧反向连向右侧")
		var polys := VesselLinkGeometry.build_passthrough_polygons([from_left], Vector2.ZERO)
		ctx.check(not polys.is_empty(), "仓库左侧反向连线应生成穿透多边形")
		var region := UiRegion.build(
				PackedVector2Array(),
				[inv_rect, right_target],
				Vector2(28.0, 8.0),
				Rect2(0, 0, 1600, 960),
				polys
		)
		ctx.check(not Geometry2D.decompose_polygon_in_convex(region).is_empty(), "仓库左侧反向连线穿透区域应能凸分解")

	var right_item := Rect2(568, 484, 32, 32)
	var from_right := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(right_item, inv_rect, inv_out),
			left_target,
			vessel_in
	)
	ctx.check(from_right != null and from_right.start_normal == Vector2.RIGHT, "贴右侧魂器连向左侧窗口应从右边出发")
	if from_right != null:
		ctx.check(is_equal_approx(from_right.start.x, inv_rect.end.x), "贴右侧魂器起点应在仓库右边")
		_check_smooth_link(ctx, from_right, "仓库右侧反向连向左侧")

	var bottom_item := Rect2(484, 568, 32, 32)
	var from_bottom := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(bottom_item, inv_rect, inv_out),
			right_target,
			vessel_in
	)
	ctx.check(from_bottom != null and from_bottom.start_normal == Vector2.DOWN, "贴底部魂器连向右侧窗口应从底边出发")
	if from_bottom != null:
		ctx.check(is_equal_approx(from_bottom.start.y, inv_rect.end.y), "贴底部魂器起点应在仓库底边")
		_check_smooth_link(ctx, from_bottom, "仓库底部连向右侧")


func _check_drag_directions(
		ctx: ScenarioContext,
		left_target: Rect2,
		right_target: Rect2,
		bottom_target: Rect2
) -> void:
	var inv_out := LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM
	var vessel_in := LinkPorts.TOP
	var drag_rect := Rect2(480, 440, 48, 96)
	var drag_left := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(drag_rect, drag_rect, inv_out),
			left_target,
			vessel_in
	)
	var drag_right := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(drag_rect, drag_rect, inv_out),
			right_target,
			vessel_in
	)
	var drag_down := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(drag_rect, drag_rect, inv_out),
			bottom_target,
			vessel_in
	)
	ctx.check(drag_left != null and drag_left.start_normal == Vector2.LEFT, "拖拽矩形图标连向左侧应从左边出发")
	ctx.check(drag_right != null and drag_right.start_normal == Vector2.RIGHT, "拖拽矩形图标连向右侧应从右边出发")
	ctx.check(drag_down != null and drag_down.start_normal == Vector2.DOWN, "拖拽矩形图标连向下方应从底边出发")


func _check_reverse_links(ctx: ScenarioContext, inv_rect: Rect2) -> void:
	var left_item := Rect2(400, 484, 32, 32)
	var inv_out := LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM
	var vessel_in := LinkPorts.TOP
	var reverse_above := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(left_item, inv_rect, inv_out),
			Rect2(720, 498, 180, 120),
			vessel_in
	)
	var reverse_below := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(left_item, inv_rect, inv_out),
			Rect2(720, 502, 180, 120),
			vessel_in
	)
	ctx.check(reverse_above != null and reverse_below != null, "反向正交跨水平线上下 2px 均应生成连线")
	if reverse_above != null and reverse_below != null:
		_check_smooth_link(ctx, reverse_above, "反向正交跨水平线(上)")
		_check_smooth_link(ctx, reverse_below, "反向正交跨水平线(下)")
		_check_link_continuity(ctx, reverse_above, reverse_below, 12.0, "反向正交跨水平线")

	var reverse_left := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(left_item, inv_rect, inv_out),
			Rect2(308, 720, 180, 120),
			vessel_in
	)
	var reverse_right := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(left_item, inv_rect, inv_out),
			Rect2(312, 720, 180, 120),
			vessel_in
	)
	ctx.check(reverse_left != null and reverse_right != null, "反向正交跨垂直线左右 2px 均应生成连线")
	if reverse_left != null and reverse_right != null:
		_check_smooth_link(ctx, reverse_left, "反向正交跨垂直线(左)")
		_check_smooth_link(ctx, reverse_right, "反向正交跨垂直线(右)")
		_check_link_continuity(ctx, reverse_left, reverse_right, 12.0, "反向正交跨垂直线")


func _check_loop_links(ctx: ScenarioContext, vessel_in: int) -> void:
	var char_src_rect := Rect2(500, 420, 320, 220)
	var char_item_rect := Rect2(540, 560, 32, 32)
	var char_out := LinkPorts.BOTTOM
	var upper_left_target := Rect2(140, 120, 200, 110)
	var upper_left_link := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(char_item_rect, char_src_rect, char_out),
			upper_left_target,
			vessel_in
	)
	ctx.check(upper_left_link != null, "人物左上方魂器应生成平滑连线")
	if upper_left_link != null:
		_check_smooth_link(ctx, upper_left_link, "人物左上方魂器")

	var directly_above_target := Rect2(460, 120, 200, 110)
	var directly_above_link := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(char_item_rect, char_src_rect, char_out),
			directly_above_target,
			vessel_in
	)
	ctx.check(directly_above_link != null, "人物正上方魂器应生成绕回连线")
	if directly_above_link != null:
		_check_smooth_link(ctx, directly_above_link, "人物正上方魂器")
		var loop_polys := VesselLinkGeometry.build_passthrough_polygons(
				[directly_above_link],
				Vector2.ZERO
		)
		ctx.equal(loop_polys.size(), 1, "正上方绕回连线应生成 1 个穿透多边形")
		var loop_region := UiRegion.build(
				PackedVector2Array(),
				[char_src_rect, directly_above_target],
				Vector2(28.0, 8.0),
				Rect2(0.0, 0.0, 1600.0, 960.0),
				loop_polys
		)
		var loop_mid := directly_above_link.point_at(0.5)
		ctx.check(Geometry2D.is_point_in_polygon(loop_mid, loop_region), "正上方绕回连线中点应落在穿透区域内")
		ctx.check(not Geometry2D.decompose_polygon_in_convex(loop_region).is_empty(), "正上方绕回连线穿透区域应能正常凸分解")


func _check_character_blend(ctx: ScenarioContext, vessel_in: int) -> void:
	var char_out := LinkPorts.BOTTOM
	var char_above_rect := Rect2(500, 118, 320, 220)
	var char_below_rect := Rect2(500, 122, 320, 220)
	var char_above_item := Rect2(520, 260, 32, 32)
	var char_below_item := Rect2(520, 264, 32, 32)
	var side_vessel_rect := Rect2(60, 340, 180, 110)
	var link_above := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(char_above_item, char_above_rect, char_out),
			side_vessel_rect,
			vessel_in
	)
	var link_below := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(char_below_item, char_below_rect, char_out),
			side_vessel_rect,
			vessel_in
	)
	ctx.check(link_above != null and link_below != null, "人物跨水平线上下 2px 均应生成连线")
	if link_above != null and link_below != null:
		_check_smooth_link(ctx, link_above, "人物跨水平线(上)")
		_check_smooth_link(ctx, link_below, "人物跨水平线(下)")
		_check_link_continuity(ctx, link_above, link_below, 12.0, "人物跨水平线")

	var blend_src_rect := Rect2(500, 266, 320, 220)
	var blend_item_rect := Rect2(520, 408, 32, 32)
	var blend_link := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(blend_item_rect, blend_src_rect, char_out),
			side_vessel_rect,
			vessel_in
	)
	ctx.check(blend_link != null, "人物过渡区中段应生成连线")
	if blend_link != null:
		_check_smooth_link(ctx, blend_link, "人物过渡区中段")


func _check_orthogonal_links(ctx: ScenarioContext, inv_out: int, vessel_in: int) -> void:
	var ortho_above_rect := Rect2(520, 198, 200, 200)
	var ortho_below_rect := Rect2(520, 202, 200, 200)
	var ortho_above_item := Rect2(600, 280, 32, 32)
	var ortho_below_item := Rect2(600, 284, 32, 32)
	var ortho_target_rect := Rect2(140, 296, 180, 110)
	var ortho_above := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(ortho_above_item, ortho_above_rect, inv_out),
			ortho_target_rect,
			vessel_in
	)
	var ortho_below := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(ortho_below_item, ortho_below_rect, inv_out),
			ortho_target_rect,
			vessel_in
	)
	ctx.check(ortho_above != null and ortho_below != null, "仓库正交跨水平线上下 2px 均应生成连线")
	if ortho_above != null and ortho_below != null:
		_check_smooth_link(ctx, ortho_above, "仓库正交跨水平线(上)")
		_check_smooth_link(ctx, ortho_below, "仓库正交跨水平线(下)")
		_check_link_continuity(ctx, ortho_above, ortho_below, 12.0, "仓库正交跨水平线")


func _check_disabled_ports(
		ctx: ScenarioContext,
		inv_rect: Rect2,
		inv_item_rect: Rect2,
		bottom_target: Rect2
) -> void:
	var inv_out := LinkPorts.LEFT | LinkPorts.RIGHT | LinkPorts.BOTTOM
	var vessel_in := LinkPorts.TOP
	var no_out := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(inv_item_rect, inv_rect, LinkPorts.NONE),
			bottom_target,
			vessel_in
	)
	ctx.check(no_out == null, "源窗口无任何 output 端口时应返回 null")
	var no_in := VesselLinkGeometry.build_link(
			VesselAnchorRegistry.Anchor.new(inv_item_rect, inv_rect, inv_out),
			bottom_target,
			LinkPorts.NONE
	)
	ctx.check(no_in == null, "目标窗口无任何 input 端口时应返回 null")


func _test_vessel_placement(ctx: ScenarioContext) -> void:
	var win_size := Vector2(208, 108)
	var viewport := Vector2(1600, 960)
	var fallback := Vector2i(20, 320)

	var src := Rect2(500, 200, 300, 200)
	var left_item := Rect2(520, 320, 64, 64)
	var right_item := Rect2(710, 320, 64, 64)

	var pos_below := VesselWindowPlacement.pick_position(
			win_size, viewport,
			VesselAnchorRegistry.Anchor.new(left_item, src),
			[],
			fallback
	)
	ctx.equal(pos_below.y, roundi(src.end.y + VesselWindowPlacement.GAP), "下方空间充足时新窗口应落在源窗口下方 44px")
	ctx.equal(
			pos_below.x,
			roundi(left_item.get_center().x - win_size.x * 0.5),
			"下方放置时新窗口应水平居中对齐源图标中心"
	)

	var first_occ := Rect2(Vector2(pos_below), win_size)
	var pos_below_second := VesselWindowPlacement.pick_position(
			win_size, viewport,
			VesselAnchorRegistry.Anchor.new(right_item, src),
			[first_occ],
			fallback
	)
	var second_rect := Rect2(Vector2(pos_below_second), win_size)
	ctx.equal(pos_below_second.y, pos_below.y, "同侧第二窗口应保持在下方同一行")
	ctx.check(not first_occ.intersects(second_rect), "同侧第二窗口应错开避免与首个窗口重叠")

	_check_side_placement(ctx, win_size, viewport, fallback)

	var no_anchor_first := VesselWindowPlacement.pick_position(
			win_size, viewport,
			null,
			[],
			fallback
	)
	ctx.equal(no_anchor_first, fallback, "无锚点时应回退到默认基准位")
	var no_anchor_second := VesselWindowPlacement.pick_position(
			win_size, viewport,
			null,
			[Rect2(Vector2(fallback), win_size)],
			fallback
	)
	ctx.equal(
			no_anchor_second,
			fallback + VesselWindowPlacement.STAGGER_OFFSET,
			"无锚点且基准位被占用时应按错开步长偏移"
	)


func _check_side_placement(
		ctx: ScenarioContext,
		win_size: Vector2,
		viewport: Vector2,
		fallback: Vector2i
) -> void:
	var bottom_src := Rect2(500, 720, 300, 200)
	var bottom_left_item := Rect2(520, 820, 64, 64)
	var pos_left := VesselWindowPlacement.pick_position(
			win_size, viewport,
			VesselAnchorRegistry.Anchor.new(bottom_left_item, bottom_src),
			[],
			fallback
	)
	ctx.equal(
			pos_left.x,
			roundi(bottom_src.position.x - VesselWindowPlacement.GAP - win_size.x),
			"下方空间不足且图标偏左时应放在源窗口左侧 44px"
	)
	ctx.equal(
			pos_left.y,
			roundi(bottom_left_item.get_center().y - win_size.y * 0.5),
			"左侧放置时新窗口应垂直居中对齐源图标中心"
	)

	var corner_src := Rect2(100, 720, 300, 200)
	var corner_left_item := Rect2(120, 820, 64, 64)
	var pos_right_fallback := VesselWindowPlacement.pick_position(
			win_size, viewport,
			VesselAnchorRegistry.Anchor.new(corner_left_item, corner_src),
			[],
			fallback
	)
	ctx.equal(
			pos_right_fallback.x,
			roundi(corner_src.end.x + VesselWindowPlacement.GAP),
			"下方与左侧均放不下时应自动改放在源窗口右侧 44px"
	)
	ctx.equal(
			pos_right_fallback.y,
			roundi(corner_left_item.get_center().y - win_size.y * 0.5),
			"右侧降级放置时仍应垂直居中对齐源图标中心"
	)

	var bottom_right_item := Rect2(710, 820, 64, 64)
	var pos_right := VesselWindowPlacement.pick_position(
			win_size, viewport,
			VesselAnchorRegistry.Anchor.new(bottom_right_item, bottom_src),
			[],
			fallback
	)
	ctx.equal(
			pos_right.x,
			roundi(bottom_src.end.x + VesselWindowPlacement.GAP),
			"下方空间不足且图标偏右时应优先放在源窗口右侧 44px"
	)

	var side_occ := Rect2(Vector2(pos_right), win_size)
	var pos_right_second := VesselWindowPlacement.pick_position(
			win_size, viewport,
			VesselAnchorRegistry.Anchor.new(bottom_right_item, bottom_src),
			[side_occ],
			fallback
	)
	var side_second_rect := Rect2(Vector2(pos_right_second), win_size)
	ctx.equal(pos_right_second.x, pos_right.x, "右侧第二窗口应保持在右侧同一列")
	ctx.check(not side_occ.intersects(side_second_rect), "右侧第二窗口应上下错开避免重叠")


func _check_link_continuity(
		ctx: ScenarioContext,
		a: VesselLink,
		b: VesselLink,
		max_diff: float,
		label: String
) -> void:
	ctx.equal(a.curve_points.size(), b.curve_points.size(), "%s 跨越前后采样点数应一致" % label)
	if a.curve_points.size() != b.curve_points.size():
		return
	var peak: float = 0.0
	for i in range(a.curve_points.size()):
		peak = maxf(peak, a.curve_points[i].distance_to(b.curve_points[i]))
	ctx.check(peak < max_diff, "%s 跨越水平线最大点偏移应平滑无突跳（peak=%.2f）" % [label, peak])


func _check_smooth_link(ctx: ScenarioContext, link: VesselLink, label: String) -> void:
	var pts := link.curve_points
	ctx.check(pts.size() >= 4, "%s 曲线采样点应充足" % label)
	if pts.size() < 4:
		return
	var first_dir := (pts[1] - pts[0]).normalized()
	var last_dir := (pts[pts.size() - 1] - pts[pts.size() - 2]).normalized()
	ctx.check(first_dir.dot(link.start_normal) > 0.9, "%s 首段应垂直于起点端口发出（dot=%.3f）" % [label, first_dir.dot(link.start_normal)])
	ctx.check(last_dir.dot(-link.end_normal) > 0.9, "%s 末段应垂直于终点端口接入（dot=%.3f）" % [label, last_dir.dot(-link.end_normal)])
	var min_dot: float = 1.0
	for i in range(1, pts.size() - 1):
		var v1 := (pts[i] - pts[i - 1]).normalized()
		var v2 := (pts[i + 1] - pts[i]).normalized()
		min_dot = minf(min_dot, v1.dot(v2))
	ctx.check(min_dot > 0.85, "%s 相邻折线夹角应平滑无尖刺（min_dot=%.3f）" % [label, min_dot])


func _curve_midpoint(link: VesselLink, origin: Vector2) -> Vector2:
	return link.point_at(0.5) + origin


func _find_link_for(links: Array[VesselLink], vessel: SoulVesselData) -> VesselLink:
	for entry in links:
		if entry.vessel == vessel:
			return entry
	return null


func _count_vessel_windows(ui: GameUI) -> int:
	var count: int = 0
	for child in ui.get_children():
		if child is SoulVesselWindow and not child.is_queued_for_deletion():
			count += 1
	return count
