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
	ctx.equal(passthrough._window_host, host, "穿透控制器和测试接口应使用同一窗口宿主")
	passthrough._dirty = false
	host.passthrough_polygons_changed.emit()
	ctx.check(passthrough._dirty, "连线多边形变化应触发穿透区域更新")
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
	ctx.check(battle._ensure_arena() != null, "按需创建战斗窗口后应能完成场景预加载")
	await tree.process_frame
	battle.queue_free()
	await tree.process_frame
	await tree.process_frame
