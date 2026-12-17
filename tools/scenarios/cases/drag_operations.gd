extends ScenarioCase

const InventoryApi := preload("res://scripts/test_api/inventory.gd")
const ZERO := Vector2i.ZERO


func case_name() -> StringName:
	return &"drag_operations"


func run(ctx: ScenarioContext) -> void:
	if Inventory.has_moving_item():
		ctx.check(false, "测试开始时不应存在手持物")
		return
	_check_chain(ctx)
	_check_split(ctx)
	_check_restore(ctx)
	_check_quick_move(ctx)
	_check_regressions(ctx)


func _check_chain(ctx: ScenarioContext) -> void:
	var drag := Inventory.drag_controller
	var source := ContainerData.new("source", 1, 1)
	var target := ContainerData.new("target", 2, 1)
	var a := ItemData.new()
	var b := ItemData.new()
	var c := ItemData.new()
	source.add_item(a)
	target.add_item(b)
	target.add_item(c)
	var events: Array[String] = []
	var started := func(container: ContainerData, _item: ItemData) -> void:
		events.append("start " + container.container_name)
	var placed := func(container: ContainerData, _item: ItemData) -> void:
		events.append("place " + container.container_name)
	var ended := func() -> void: events.append("end")
	drag.drag_started.connect(started)
	drag.placed.connect(placed)
	drag.drag_ended.connect(ended)
	ctx.check(drag.pick_from_container(source, ZERO, ZERO, 48), "拿起来源物品")
	ctx.check(not drag.drop_on_container(target, Vector2i.LEFT), "无效投放不产生落点通知")
	ctx.check(drag.drop_on_container(target, ZERO) and drag.moving_item == b, "换出第二件")
	ctx.check(drag.drop_on_container(target, Vector2i.RIGHT) and drag.moving_item == c, "再换出第三件")
	ctx.check(drag.drop_on_container(source, ZERO), "放妥最后一件")
	drag.drag_started.disconnect(started)
	drag.placed.disconnect(placed)
	drag.drag_ended.disconnect(ended)
	ctx.equal(events, ["start source", "place target", "place target", "place source", "end"], "单次拖拽链")
	ctx.equal(source.items, [c], "来源仅有第三件")
	ctx.check(target.items.size() == 2 and target.has_item(a) and target.has_item(b), "目标保留前两件")


func _check_split(ctx: ScenarioContext) -> void:
	var drag := Inventory.drag_controller
	var bag := ContainerData.new("bag", 1, 1)
	var stack := StackableData.new()
	stack.stack_size = 10
	stack.current_amount = 9
	bag.add_item(stack)
	var part := drag.split_from(bag, ZERO, ZERO, 48)
	ctx.check(part != null and part.current_amount == 5 and stack.current_amount == 4, "拆分奇数堆")
	ctx.check(drag.split_from(bag, ZERO, ZERO, 48) == null, "手持期间不能再次拆分")
	ctx.check(drag.cancel(), "无空格时仍能合回原堆")
	ctx.check(stack.current_amount == 9 and bag.items.size() == 1 and not drag.is_dragging(), "取消不丢数量")


func _check_restore(ctx: ScenarioContext) -> void:
	var drag := Inventory.drag_controller
	var source := ContainerData.new("full", 2, 1)
	var item := ItemData.new()
	var blocker := ItemData.new()
	source.add_item(item)
	source.add_item(blocker)
	ctx.check(drag.pick_from_container(source, ZERO, ZERO, 48), "记录原位")
	source.add_item(ItemData.new())
	var before := GameFlow.get_state_snapshot()
	var changes: Array[String] = []
	var changing := func() -> void: changes.append("切档")
	var toast := func(message: String) -> void: changes.append(message)
	GameFlow.session_will_change.connect(changing)
	GameFlow.toast_requested.connect(toast)
	GameFlow.request_new_game()
	GameFlow.session_will_change.disconnect(changing)
	GameFlow.toast_requested.disconnect(toast)
	ctx.equal(GameFlow.get_state_snapshot(), before, "恢复失败不改变会话或角色")
	ctx.check(changes.size() == 1 and changes[0].contains("无法放下"), "仅提示失败，不发出会话切换")
	ctx.check(drag.moving_item == item and not source.has_item(item), "来源满时只保留手持实例")
	source.remove_item(blocker)
	ctx.check(drag.cancel(), "腾出其他格后重新取消")
	ctx.equal(source.find_item_data_by_grid(Vector2i.RIGHT), item, "原位被占时恢复至其他合法格")


func _check_quick_move(ctx: ScenarioContext) -> void:
	var repo := ContainerRepository.instance
	var source := repo.add_container("drag_test_source", 2, 1, [])
	var target := repo.add_container("drag_test_target", 2, 1, [])
	repo.add_quick_move_relation(source.container_name, target.container_name)
	var item := ItemData.new()
	source.add_item(item)
	ctx.check(not Inventory.quick_move_from(source, ZERO), "不能移入关闭的目标")
	Inventory.opened_containers.append(target.container_name)
	ctx.check(Inventory.quick_move_from(source, ZERO), "快捷移动到已打开的目标")
	ctx.check(source.items.is_empty() and target.has_item(item), "快捷移动保留原实例")
	ctx.check(InventoryApi.pick_up_item(target.container_name, ZERO), "测试入口拿起同一物品")
	ctx.check(InventoryApi.drop_moving_item(source.container_name, ZERO), "测试入口调用相同放置逻辑")
	ctx.check(source.has_item(item) and not Inventory.has_moving_item(), "放置后手持归空")
	Inventory.opened_containers.erase(target.container_name)
	repo.remove_quick_move_relation(source.container_name, target.container_name)
	repo.remove_container(source.container_name)
	repo.remove_container(target.container_name)


func _check_regressions(ctx: ScenarioContext) -> void:
	_check_placed_signal_atomicity(ctx)
	_check_wide_split_and_atomic_stack_restore(ctx)
	_check_item_view_reparent_and_bind_null(ctx)


func _check_placed_signal_atomicity(ctx: ScenarioContext) -> void:
	var drag := Inventory.drag_controller
	var source := ContainerData.new("atom_src", 1, 1)
	var target := ContainerData.new("atom_dst", 1, 1)
	var item := ItemData.new()
	source.add_item(item)
	var state_ok := [false]
	var on_placed := func(_c: ContainerData, _i: ItemData) -> void:
		state_ok[0] = not drag.is_dragging() and not drag.cancel()
	drag.placed.connect(on_placed)
	drag.pick_from_container(source, ZERO, ZERO, 48)
	ctx.check(drag.drop_on_container(target, ZERO), "信号原子性测试放下成功")
	drag.placed.disconnect(on_placed)
	ctx.check(state_ok[0], "placed 回调期间已完成清手且重入 cancel 无效")
	ctx.check(target.has_item(item) and not source.has_item(item), "未发生重复恢复")


func _check_wide_split_and_atomic_stack_restore(ctx: ScenarioContext) -> void:
	var drag := Inventory.drag_controller
	var bag := ContainerData.new("wide_split_bag", 2, 1)
	var stack := StackableData.new()
	stack.columns = 2
	stack.stack_size = 10
	stack.current_amount = 8
	bag.add_item(stack)
	var part := drag.split_from(bag, Vector2i.RIGHT, Vector2i.RIGHT, 48)
	ctx.check(part != null and drag.cancel(), "2x1 物品非零偏移拆分可原位恢复")
	ctx.equal(stack.current_amount, 8, "恢复后合并回完整数量")

	var partial := drag.split_from(bag, ZERO, ZERO, 48)
	var blocker := StackableData.new()
	blocker.item_name = stack.item_name
	blocker.stack_size = 10
	blocker.current_amount = 9
	bag.clear()
	bag.add_item(blocker)
	ctx.check(not drag.cancel(), "剩余容量不足容纳整堆时取消应原子失败")
	ctx.equal(blocker.current_amount, 9, "取消失败不应部分写入目标堆")
	ctx.equal(partial.current_amount, 4, "取消失败不应扣减手持堆数量")
	drag.finish()


func _check_item_view_reparent_and_bind_null(ctx: ScenarioContext) -> void:
	var soul := ContentDB.get_soul(&"bing_cha_ji_soul").make_instance() as SoulData
	var host_a := Control.new()
	var host_b := Control.new()
	var parent := (Engine.get_main_loop() as SceneTree).current_scene
	parent.add_child(host_a)
	parent.add_child(host_b)
	var view := ItemView.new(soul, 48)
	host_a.add_child(view)
	host_a.remove_child(view)
	host_b.add_child(view)
	var rt := SoulRuntime.new(soul)
	SoulRuntimeDB.register(rt)
	rt.haste_seconds = 1.5
	rt.changed.emit()
	var badge := view.get_node_or_null("HasteBadge") as Control
	ctx.check(badge != null and badge.visible, "ItemView 重挂后 SoulItemOverlay 仍接收更新")
	SoulRuntimeDB.unregister(rt)
	parent.remove_child(host_a)
	parent.remove_child(host_b)
	host_a.free()
	host_b.free()

	var inv_view := InventoryView.new()
	inv_view.container_name = "bind_null_test"
	parent.add_child(inv_view)
	var test_container := ContainerData.new("bind_null_test", 1, 1)
	inv_view.bind(test_container)
	ctx.check(Inventory.opened_containers.has("bind_null_test"), "绑定容器登记打开列表")
	inv_view.bind(null)
	ctx.equal(inv_view.container_name, "", "bind(null) 清空容器名")
	ctx.check(not Inventory.opened_containers.has("bind_null_test"), "bind(null) 不回写旧容器名")
	parent.remove_child(inv_view)
	inv_view.free()
