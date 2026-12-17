extends ScenarioCase


func case_name() -> StringName:
	return &"workbench_fx_and_drag_rotate"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	var wb_scene := load("res://engine_tools/workbench/game_workbench.tscn") as PackedScene
	ctx.check(wb_scene != null, "game_workbench.tscn 应加载成功")
	if wb_scene == null:
		return

	var workbench := wb_scene.instantiate() as GameWorkbench
	ctx.check(workbench != null, "GameWorkbench 应成功实例化")
	if workbench == null:
		return

	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var host := SubViewport.new()
	host.size = Vector2i(1280, 720)
	host.add_child(workbench)
	tree.root.add_child(host)
	await tree.process_frame
	await tree.process_frame

	await _verify_fx_actor_and_vessel_selection(ctx, workbench, tree)
	await _verify_stage_drag_rotation(ctx, workbench, host, tree)

	tree.root.remove_child(host)
	host.free()
	await tree.process_frame


func _verify_fx_actor_and_vessel_selection(
		ctx: ScenarioContext,
		workbench: GameWorkbench,
		tree: SceneTree
) -> void:
	workbench._switch_tab(WorkbenchCommands.TabMode.FX)
	await tree.process_frame

	var actors := workbench._fx_panel._actors
	var renderer := workbench._stage._renderer
	var expected_chars: int = 0
	for ch in CharacterCatalog.all():
		if ch != null and ch.profile != null:
			expected_chars += 1

	ctx.check(actors._char_opt != null, "FX 面板应存在角色下拉框")
	ctx.equal(actors._char_opt.item_count, expected_chars, "角色下拉框应列出全部有效主角")
	ctx.check(actors._char_opt.item_count >= 3, "主角数量应至少为 3")

	ctx.check(actors._vessel_opt != null, "FX 面板应存在魂器下拉框")
	ctx.equal(actors._vessel_opt.get_item_text(0), "不挂载", "魂器下拉框第 0 项应为「不挂载」")
	ctx.equal(
			actors._vessel_opt.item_count,
			workbench._data.vessels.size() + 1,
			"魂器下拉框项数应等于魂器数 + 1"
	)
	if not workbench._data.vessels.is_empty():
		ctx.check(renderer.attached_vessel != null, "进入 FX 页默认应挂载第 1 个魂器")

	actors._char_opt.select(1)
	actors._char_opt.item_selected.emit(1)
	var second_char := actors._characters[1]
	ctx.equal(renderer.player_profile, second_char.profile, "切换角色下拉框后舞台应切换到第 2 个主角")

	workbench._switch_tab(WorkbenchCommands.TabMode.MONSTER)
	await tree.process_frame
	workbench._switch_tab(WorkbenchCommands.TabMode.FX)
	await tree.process_frame
	ctx.equal(renderer.player_profile, second_char.profile, "在怪物页切回 FX 页后应保留上次选中的角色")

	await _verify_fx_vessel_and_inherit(ctx, workbench, tree)


func _verify_fx_vessel_and_inherit(
		ctx: ScenarioContext,
		workbench: GameWorkbench,
		tree: SceneTree
) -> void:
	var actors := workbench._fx_panel._actors
	var renderer := workbench._stage._renderer

	actors._vessel_opt.select(0)
	actors._vessel_opt.item_selected.emit(0)
	ctx.equal(renderer.attached_vessel, null, "选择「不挂载」应清空挂接魂器")
	ctx.check(not renderer.vessel_mmi.visible, "不挂载时魂器实例应隐藏")

	if workbench._data.vessels.size() > 1:
		actors._vessel_opt.select(2)
		actors._vessel_opt.item_selected.emit(2)
		var second_vessel := workbench._data.vessels[1].get("resource") as SoulVesselData
		ctx.equal(renderer.attached_vessel, second_vessel, "切换魂器下拉框后应更新挂接魂器")
		ctx.check(renderer.vessel_mmi.visible, "挂载有效魂器时魂器实例应显示")

	workbench._switch_tab(WorkbenchCommands.TabMode.MONSTER)
	workbench._monster_panel.select_player_by_id(&"wolf_warrior")
	await tree.process_frame
	workbench._switch_tab(WorkbenchCommands.TabMode.FX)
	await tree.process_frame
	var wolf := CharacterCatalog.get_by_id(&"wolf_warrior")
	ctx.equal(renderer.player_profile, wolf.profile, "在怪物/主角页选中狼女再切到 FX 页时应自动继承狼女")


func _verify_stage_drag_rotation(
		ctx: ScenarioContext,
		workbench: GameWorkbench,
		host: SubViewport,
		tree: SceneTree
) -> void:
	var renderer := workbench._stage._renderer
	var stage_center := workbench.get_rect().get_center()

	renderer.yaw_degrees = 0.0
	await _drag_on_viewport(host, tree, stage_center, Vector2(40.0, 0.0))
	ctx.check(
			absf(renderer.yaw_degrees) > 10.0,
			"FX 页舞台左键拖拽应旋转角色，当前 yaw=%.2f" % renderer.yaw_degrees
	)
	ctx.check(not workbench._stage.is_dragging(), "松开左键后应结束拖拽状态")

	await _click_mouse_button(host, tree, stage_center, MOUSE_BUTTON_RIGHT, false)
	ctx.check(
			is_equal_approx(renderer.yaw_degrees, 0.0),
			"右键舞台应将角色朝向归零，当前 yaw=%.2f" % renderer.yaw_degrees
	)

	await _drag_on_viewport(host, tree, stage_center, Vector2(-35.0, 0.0))
	ctx.check(absf(renderer.yaw_degrees) > 10.0, "再次左键拖拽应旋转角色")
	await _click_mouse_button(host, tree, stage_center, MOUSE_BUTTON_LEFT, true)
	ctx.check(
			is_equal_approx(renderer.yaw_degrees, 0.0),
			"左键双击舞台应将角色朝向归零，当前 yaw=%.2f" % renderer.yaw_degrees
	)

	var left_panel_center := workbench._fx_panel._left_panel.get_global_rect().get_center()
	await _drag_on_viewport(host, tree, left_panel_center, Vector2(40.0, 0.0))
	ctx.check(not workbench._stage.is_dragging(), "在左侧面板内拖拽不应进入舞台旋转状态")
	ctx.check(
			is_equal_approx(renderer.yaw_degrees, 0.0),
			"在左侧面板内拖拽不应旋转舞台角色，当前 yaw=%.2f" % renderer.yaw_degrees
	)

	workbench._switch_tab(WorkbenchCommands.TabMode.MONSTER)
	await tree.process_frame
	renderer.yaw_degrees = 0.0
	await _drag_on_viewport(host, tree, stage_center, Vector2(36.0, 0.0))
	ctx.check(
			absf(renderer.yaw_degrees) > 10.0,
			"怪物/主角页舞台左键拖拽应旋转角色，当前 yaw=%.2f" % renderer.yaw_degrees
	)


func _drag_on_viewport(
		host: SubViewport,
		tree: SceneTree,
		pos: Vector2,
		delta: Vector2
) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	host.push_input(down)

	var motion := InputEventMouseMotion.new()
	motion.position = pos + delta
	motion.global_position = pos + delta
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	host.push_input(motion)

	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos + delta
	up.global_position = pos + delta
	host.push_input(up)
	await tree.process_frame


func _click_mouse_button(
		host: SubViewport,
		tree: SceneTree,
		pos: Vector2,
		button_idx: MouseButton,
		double_click: bool
) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = button_idx
	down.pressed = true
	down.double_click = double_click
	down.position = pos
	down.global_position = pos
	host.push_input(down)

	var up := InputEventMouseButton.new()
	up.button_index = button_idx
	up.pressed = false
	up.position = pos
	up.global_position = pos
	host.push_input(up)
	await tree.process_frame
