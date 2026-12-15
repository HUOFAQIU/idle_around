class_name VesselPlacementChecks
extends RefCounted


static func test_vessel_placement(ctx: ScenarioContext) -> void:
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


static func _check_side_placement(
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
