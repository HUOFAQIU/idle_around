extends ScenarioCase


func case_name() -> StringName:
	return &"workbench_post_pixel_toggle"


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
	tree.root.add_child(workbench)
	await tree.process_frame

	var view := workbench._stage.get_view()
	ctx.check(view != null, "Workbench 应初始化 BattleView3D")
	if view == null:
		tree.root.remove_child(workbench)
		workbench.free()
		return

	view.set_size(Vector2(1280.0, 720.0))
	view._rig.resize_to_display(Vector2(1280.0, 720.0))

	ctx.check(workbench._toolbar.post_pixel_btn != null, "Workbench 舞台工具栏应存在像素后处理开关按钮")
	if workbench._toolbar.post_pixel_btn != null:
		ctx.check(workbench._toolbar.post_pixel_btn.button_pressed, "像素后处理开关默认应处于开启状态")
	ctx.check(view.is_post_pixel_enabled(), "BattleView3D 默认应开启 2D 后处理与像素化输出")
	ctx.check(view.sub_vp.use_hdr_2d, "开启状态下 SubViewport 应启用 HDR 2D")
	ctx.equal(view.post_rect.material, view._rig.post_mat, "开启状态下 PostProcessRect 应挂载 post_mat")
	ctx.check(
			view.sub_vp.size.x < 1280 and view.sub_vp.size.y < 720,
			"开启状态下 SubViewport 应按低分像素化缩放，实际=%s" % str(view.sub_vp.size)
	)

	if workbench._toolbar.post_pixel_btn != null:
		workbench._toolbar.post_pixel_btn.button_pressed = false

	ctx.check(not view.is_post_pixel_enabled(), "关闭开关后应禁用 2D 后处理与像素化输出")
	ctx.check(not view.sub_vp.use_hdr_2d, "关闭开关后 SubViewport 应关闭 HDR 2D 以确保 sRGB 直出")
	ctx.equal(view.post_rect.material, null, "关闭开关后 PostProcessRect.material 应清空")
	ctx.equal(view.sub_vp.size, Vector2i(1280, 720), "关闭开关后 SubViewport 应以 1280x720 原生分辨率输出")

	view._rig.update_ortho_camera(BattleView3D.BASE_VIEW_H, Vector3(0.37, 0.45, 0.21))
	ctx.equal(view._rig.sub_texel, Vector2.ZERO, "关闭像素化后 sub_texel 偏移应归零")
	ctx.equal(view._rig.dither_ofs, Vector2.ZERO, "关闭像素化后 dither_ofs 偏移应归零")

	if workbench._toolbar.post_pixel_btn != null:
		workbench._toolbar.post_pixel_btn.button_pressed = true

	ctx.check(view.is_post_pixel_enabled(), "重新开启开关后应恢复 2D 后处理与像素化输出")
	ctx.check(view.sub_vp.use_hdr_2d, "重新开启后 SubViewport 应恢复 HDR 2D")
	ctx.equal(view.post_rect.material, view._rig.post_mat, "重新开启后 PostProcessRect 应恢复挂载 post_mat")
	ctx.check(
			view.sub_vp.size.x < 1280 and view.sub_vp.size.y < 720,
			"重新开启后 SubViewport 应恢复低分像素化尺寸，实际=%s" % str(view.sub_vp.size)
	)

	tree.root.remove_child(workbench)
	workbench.free()
	await tree.process_frame
