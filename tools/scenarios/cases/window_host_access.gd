extends ScenarioCase

const Common := preload("res://scripts/test_api/common.gd")


func case_name() -> StringName:
	return &"window_host_access"


func needs_main_scene() -> bool:
	return true


func run(ctx: ScenarioContext) -> void:
	var host := Common.find_node_in_scene(WindowHost) as WindowHost
	var passthrough := WindowPassthrough.instance
	ctx.check(host != null, "主场景应提供窗口宿主")
	ctx.check(passthrough != null, "主场景应包含穿透控制器")
	if host == null or passthrough == null:
		return
	ctx.check(Common.ensure_panel(&"missing_panel") == null, "未注册窗口应返回空")
	for panel_id in [&"inventory", &"shop", &"terminal", &"mod", &"battle"]:
		var panel := Common.ensure_panel(panel_id)
		ctx.check(panel != null, "应能按需创建窗口 %s" % panel_id)
		ctx.equal(Common.ensure_panel(panel_id), panel, "重复请求应复用窗口 %s" % panel_id)
	var battle := host.ensure_panel(&"battle") as BattleWindow
	ctx.check(battle != null, "战斗窗口应具有 BattleWindow 类型")
	if battle == null:
		return
	var tree := battle.get_tree()
	await tree.process_frame
	ctx.check(Common.show_window(battle), "应能打开战斗窗口")
	await tree.process_frame
	ctx.check(battle.battle_arena != null and battle.battle_arena.is_visible_in_tree(), "打开窗口应显示战斗场景")
	var rect := battle.get_global_rect().intersection(battle.get_viewport_rect())
	ctx.check(passthrough.get_hit_rects().has(rect), "打开战斗窗口后应将可见区域加入鼠标命中范围")
	battle.hide()
	await tree.process_frame
	ctx.check(not passthrough.get_hit_rects().has(rect), "隐藏战斗窗口后应移除其鼠标命中区域")
	battle.queue_free()
	await tree.process_frame
	await tree.process_frame
