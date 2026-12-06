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
	ctx.check(win_a != null and win_a.visible, "第一盏煤油灯应打开可见魂器窗口")
	ctx.check(win_b != null and win_b.visible, "第二盏煤油灯应打开可见魂器窗口")
	ctx.check(win_a != null and win_b != null and win_a != win_b, "两盏煤油灯应各自打开独立窗口")

	if win_a != null and win_b != null:
		ctx.check(win_a.get_vessel() == lamp_a, "第一窗口应绑定第一盏煤油灯")
		ctx.check(win_b.get_vessel() == lamp_b, "第二窗口应绑定第二盏煤油灯")
		ctx.check(win_a.position != win_b.position, "两个煤油灯窗口位置应错开（a=%s, b=%s, size_a=%s, vis_rect=%s）" % [win_a.position, win_b.position, win_a.size, win_a.get_viewport().get_visible_rect().size])

	ctx.check(GBIS.opened_containers.has(container_a), "第一盏煤油灯容器应进入 opened_containers")
	ctx.check(GBIS.opened_containers.has(container_b), "第二盏煤油灯容器应进入 opened_containers")

	var orig_pos_a := win_a.position if win_a != null else Vector2.ZERO

	GBIS.sig_item_activated.emit(lamp_a)
	ctx.equal(ui.get_vessel_window(lamp_a), win_a, "重复激活同一煤油灯应复用原窗口")
	ctx.equal(_count_vessel_windows(ui), 2, "重复激活后魂器窗口总数仍应为 2")
	ctx.equal(ui.panel_manager.get_active(), win_a, "重复激活同一煤油灯应将其置顶激活")

	GBIS.sig_inv_item_removed.emit("test_equip", lamp_a)
	await tree.process_frame
	ctx.check(ui.get_vessel_window(lamp_a) == null, "移除第一盏煤油灯后其窗口应关闭并销毁")
	ctx.check(is_instance_valid(win_b) and win_b.visible, "移除第一盏煤油灯不应影响第二盏煤油灯窗口")
	ctx.check(not GBIS.opened_containers.has(container_a), "移除第一盏煤油灯后其容器应移出 opened_containers")
	ctx.check(GBIS.opened_containers.has(container_b), "第二盏煤油灯容器仍应在 opened_containers 中")

	GBIS.sig_item_activated.emit(lamp_a)
	var win_a_reopened := ui.get_vessel_window(lamp_a) as SoulVesselWindow
	ctx.check(win_a_reopened != null and win_a_reopened.visible, "重新激活第一盏煤油灯应再次打开窗口")
	if win_a_reopened != null and win_b != null:
		ctx.equal(win_a_reopened.position, orig_pos_a, "空出首个槽位后新开窗口应回到原错开基准位")
		ctx.check(win_a_reopened.position != win_b.position, "重新打开的窗口位置不应与第二窗口重叠（reopened=%s, b=%s）" % [win_a_reopened.position, win_b.position])

	ui.close_all_panels()
	await tree.process_frame
	ctx.check(ui.get_vessel_window(lamp_a) == null, "close_all_panels 后第一窗口应销毁")
	ctx.check(ui.get_vessel_window(lamp_b) == null, "close_all_panels 后第二窗口应销毁")
	ctx.check(not GBIS.opened_containers.has(container_a), "close_all_panels 后第一容器应移出 opened_containers")
	ctx.check(not GBIS.opened_containers.has(container_b), "close_all_panels 后第二容器应移出 opened_containers")

	await _test_vessel_links(ctx, ui, tree, template)

	host.get_parent().remove_child(host)
	host.queue_free()
	await tree.process_frame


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
	link_layer.sync_links()

	var links := link_layer.get_links()
	ctx.equal(links.size(), 2, "打开两个已装备煤油灯窗口后应生成 2 条连线")
	var link_a := _find_link_for(links, lamp_a)
	var link_b := _find_link_for(links, lamp_b)
	ctx.check(not link_a.is_empty(), "应存在第一盏煤油灯连线")
	ctx.check(not link_b.is_empty(), "应存在第二盏煤油灯连线")
	if not link_a.is_empty() and not link_b.is_empty():
		ctx.check(
			not (link_a["start"] as Vector2).is_equal_approx(link_b["start"] as Vector2),
			"两盏煤油灯连线起点应各自对齐对应图标位置"
		)
		ctx.check(
			not (link_a["end"] as Vector2).is_equal_approx(link_b["end"] as Vector2),
			"两盏煤油灯连线终点应各自对齐对应魂器窗口"
		)
		ctx.check(not bool(link_a["highlighted"]), "未聚焦且未置顶的第一条连线不应高亮")
		ctx.check(bool(link_b["highlighted"]), "后打开置顶的第二条连线应高亮")
		var link_polys := ui.get_passthrough_polygons()
		ctx.equal(link_polys.size(), 2, "两条连线应生成 2 个穿透多边形")
		var region := UiRegion.build(
			PackedVector2Array(),
			ui.get_passthrough_rects(),
			28.0,
			Rect2(0.0, 0.0, 1600.0, 960.0),
			8.0,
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

	GBIS.item_focus_service.focus_item(lamp_a, ContainerIds.VESSEL_GRID)
	link_layer.sync_links()
	link_a = _find_link_for(link_layer.get_links(), lamp_a)
	ctx.check(bool(link_a.get("highlighted", false)), "悬停第一盏煤油灯时其连线应高亮")

	GBIS.item_focus_service.item_lose_focus()
	await tree.process_frame
	link_layer.sync_links()
	link_a = _find_link_for(link_layer.get_links(), lamp_a)
	ctx.check(not bool(link_a.get("highlighted", true)), "移开悬停后第一条连线应取消高亮")

	ui.close_panel(&"character")
	await tree.process_frame
	link_layer.sync_links()
	ctx.equal(link_layer.get_links().size(), 0, "隐藏人物窗口后连线应自动隐藏")

	ui.open_panel(&"character")
	await tree.process_frame
	link_layer.sync_links()
	ctx.equal(link_layer.get_links().size(), 2, "重新打开人物窗口后两条连线应恢复")

	GBIS.inventory_service.remove_item_from_container(equip_container, lamp_a)
	await tree.process_frame
	link_layer.sync_links()
	links = link_layer.get_links()
	ctx.equal(links.size(), 1, "卸下第一盏煤油灯后应只剩 1 条连线")
	ctx.check(not _find_link_for(links, lamp_b).is_empty(), "卸下第一盏后应保留第二盏煤油灯连线")

	GBIS.item_focus_service.item_lose_focus()
	ui.close_all_panels()
	equip_container.clear()
	GBIS.sig_inv_refresh.emit()
	await tree.process_frame


func _curve_midpoint(link: Dictionary, origin: Vector2) -> Vector2:
	var start: Vector2 = link["start"]
	var end: Vector2 = link["end"]
	var start_normal: Vector2 = link["start_normal"]
	var end_normal: Vector2 = link["end_normal"]
	var tangent := clampf(
		start.distance_to(end) * VesselLinkLayer.TANGENT_FACTOR,
		VesselLinkLayer.TANGENT_MIN,
		VesselLinkLayer.TANGENT_MAX
	)
	var p1 := start + start_normal * tangent
	var p2 := end + end_normal * tangent
	return start.bezier_interpolate(p1, p2, end, 0.5) + origin


func _find_link_for(links: Array[Dictionary], vessel: SoulVesselData) -> Dictionary:
	for entry in links:
		if entry.get("vessel") == vessel:
			return entry
	return {}


func _count_vessel_windows(ui: GameUI) -> int:
	var count := 0
	for child in ui.get_children():
		if child is SoulVesselWindow and not child.is_queued_for_deletion():
			count += 1
	return count
