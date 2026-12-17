class_name VesselLinkChecks
extends RefCounted


static func test_link_port_rules(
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

	ctx.check(GBIS.inventory_service.add_template(equip_container, template), "端口测试应能添加煤油灯")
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


static func _check_panel_ports(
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


static func _check_character_link(
		ctx: ScenarioContext,
		link_layer: VesselLinkLayer,
		char_win: CharacterWindow,
		vessel_win: SoulVesselWindow,
		lamp: SoulVesselData
) -> void:
	var links := link_layer.get_links() if link_layer != null else ([] as Array[VesselLink])
	var link := find_link_for(links, lamp)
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


static func _check_drag_ports(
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
			GBIS.drag_controller.pick_from_container(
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
	var drag_link := find_link_for(link_layer.get_links(), lamp)
	ctx.check(drag_link != null, "拖拽至魂器窗口正下方时应保持连线")
	if drag_link != null:
		ctx.check(drag_link.start_normal != Vector2.UP, "拖拽图标未开放上 output 时起点法线不应朝上")
		ctx.equal(drag_link.end_normal, Vector2.UP, "拖拽图标连向魂器窗口时终点法线应朝上")
	GBIS.drag_controller.cancel()
	await tree.process_frame


static func _check_horizontal_ports(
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


static func _check_vertical_ports(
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


static func _check_edge_items(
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


static func _check_drag_directions(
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


static func _check_reverse_links(ctx: ScenarioContext, inv_rect: Rect2) -> void:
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


static func _check_loop_links(ctx: ScenarioContext, vessel_in: int) -> void:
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


static func _check_character_blend(ctx: ScenarioContext, vessel_in: int) -> void:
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


static func _check_orthogonal_links(ctx: ScenarioContext, inv_out: int, vessel_in: int) -> void:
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


static func _check_disabled_ports(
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


static func _check_link_continuity(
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


static func _check_smooth_link(ctx: ScenarioContext, link: VesselLink, label: String) -> void:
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


static func curve_midpoint(link: VesselLink, origin: Vector2) -> Vector2:
	return link.point_at(0.5) + origin


static func find_link_for(links: Array[VesselLink], vessel: SoulVesselData) -> VesselLink:
	for entry in links:
		if entry.vessel == vessel:
			return entry
	return null
