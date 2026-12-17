extends ScenarioCase


func case_name() -> StringName:
	return &"inventory_baseline"


func run(ctx: ScenarioContext) -> void:
	var first := Warehouse.get_page_container(Warehouse.PAGE_COUNT - 2)
	var second := Warehouse.get_page_container(Warehouse.PAGE_COUNT - 1)
	var drag := Inventory.drag_controller
	if first == null or second == null or drag.is_dragging():
		ctx.check(false, "需要两页仓库且没有手持物品")
		return
	if not first.items.is_empty() or not second.items.is_empty():
		ctx.check(false, "基线测试需要空的末两页仓库")
		return
	_check_instances(ctx)
	_check_swap(ctx, first, second)
	if drag.is_dragging():
		drag.finish()
	first.clear()
	second.clear()
	_check_split(ctx, first, second)
	if drag.is_dragging():
		drag.finish()
	first.clear()
	second.clear()


func _check_swap(ctx: ScenarioContext, first: ContainerData, second: ContainerData) -> void:
	var template := ContentDB.get_vessel(&"mei_you_deng_vessel")
	var lamp := template.make_instance() as SoulVesselData
	var other := template.make_instance() as SoulVesselData
	var soul := ContentDB.get_soul(&"bing_cha_ji_soul").make_instance() as SoulData
	soul.emotions = {&"damage": 100}
	var anchor := Vector2i(2, 0)
	var contents := lamp.ensure_contents()
	ctx.check(not contents.try_add_to_grid(soul, anchor).is_empty(), "魂灵装入指定列")
	ctx.check(not first.try_add_to_grid(lamp, anchor).is_empty(), "第一页放入魂器")
	ctx.check(not second.try_add_to_grid(other, Vector2i.ZERO).is_empty(), "第二页放入同模板魂器")
	var drag := Inventory.drag_controller
	ctx.check(drag.pick_from_container(first, anchor + Vector2i.ONE, Vector2i.ONE, 48), "从右下格拿起")
	ctx.check(not drag.drop_on_container(second, Vector2i.ZERO), "偏移导致越界时拒绝放置")
	ctx.check(drag.moving_item == lamp and first.items.is_empty(), "拒绝后保持唯一手持实例")
	var participant := PageSave.new()
	ctx.check(not participant.block_load_reason().is_empty(), "手持期间阻止直接读档")
	var document := {}
	participant.collect_into(document)
	ctx.check(drag.drop_on_container(second, Vector2i.ONE), "跨页交换")
	ctx.check(drag.moving_item == other, "换出物继续手持")
	ctx.equal(second.find_item_data_by_grid(Vector2i.ZERO), lamp, "偏移还原目标锚点")
	ctx.check(drag.drop_on_container(first, anchor + Vector2i.ONE), "换出物放回第一页")
	ctx.equal(first.find_item_data_by_grid(anchor), other, "同模板实例身份不混淆")
	ctx.check(lamp.contents == contents and contents.has_item(soul), "移动魂器保留原容器与魂灵")
	ctx.check(drag.pick_from_container(first, anchor, Vector2i.ZERO, 48), "再次拿起")
	ctx.check(drag.cancel(), "取消移动")
	ctx.equal(first.find_item_data_by_grid(anchor), other, "恢复原锚点")
	ctx.check(not drag.is_dragging() and first.items.size() + second.items.size() == 2, "两件魂器守恒")
	_check_detached(ctx, document, lamp, soul, anchor)


func _check_detached(
		ctx: ScenarioContext,
		document: Dictionary,
		lamp: SoulVesselData,
		soul: SoulData,
		anchor: Vector2i
) -> void:
	var detached: Array[Dictionary] = document[SaveDocument.KEY_DETACHED]
	ctx.equal(detached.size(), 1, "只保存一件手持物")
	if detached.size() != 1:
		return
	var restored := _restore_pages(ctx, document)
	ctx.check(restored != null and restored != lamp, "手持魂器可独立解码")
	if restored == null:
		return
	ctx.equal(restored.content_id, lamp.content_id, "魂器模板保留")
	var contents := restored.ensure_contents()
	ctx.equal(contents.items.size(), 1, "嵌套魂灵只恢复一次")
	var nested := contents.find_item_data_by_grid(anchor) as SoulData
	ctx.check(nested != null and nested.content_id == soul.content_id, "魂灵模板与锚点保留")
	if nested != null:
		ctx.equal(nested.emotions, soul.emotions, "魂灵实例情绪保留")
	ctx.equal(SaveCodec.encode_item(restored), detached[0], "重新编码保留嵌套位置和属性")


func _restore_pages(ctx: ScenarioContext, document: Dictionary) -> SoulVesselData:
	var participant := PageSave.new()
	var previous := Warehouse.get_all_items()
	participant.apply_from(document, true)
	var restored: SoulVesselData
	var count: int = 0
	for item in Warehouse.get_all_items():
		if previous.has(item):
			continue
		count += 1
		var page := Warehouse.find_item_page(item)
		var vessel := item as SoulVesselData
		if vessel != null and not vessel.ensure_contents().items.is_empty():
			restored = vessel
		else:
			ctx.equal(page, Warehouse.PAGE_COUNT - 1, "未拿起的魂器仍在原页")
		Warehouse.get_page_container(page).remove_item(item)
	ctx.equal(count, 2, "两页恢复一件原地物品和一件手持物品")
	ctx.check(participant.get_orphaned_records().is_empty(), "恢复后没有未归位物品")
	return restored


func _check_split(ctx: ScenarioContext, first: ContainerData, second: ContainerData) -> void:
	var stack := StackableData.new()
	stack.stack_size = 10
	stack.current_amount = 7
	var target := stack.duplicate() as StackableData
	target.current_amount = 8
	first.add_item(stack)
	second.add_item(target)
	var drag := Inventory.drag_controller
	var part := drag.split_from(first, Vector2i.ZERO, Vector2i.ZERO, 48) as StackableData
	ctx.check(part != null and drag.moving_item == part and part != stack, "拆分独立手持实例")
	if part == null:
		return
	ctx.check(stack.current_amount == 3 and part.current_amount == 4, "奇数拆分为 3 和 4")
	ctx.check(not drag.drop_on_container(second, Vector2i.ZERO), "部分堆叠后拖拽未完成")
	ctx.equal(target.current_amount, 10, "目标堆叠至上限")
	ctx.check(drag.moving_item == part and part.current_amount == 2, "保留余量")
	ctx.check(drag.drop_on_container(first, Vector2i.ZERO), "余量合回来源")
	ctx.check(not drag.is_dragging() and stack.current_amount + target.current_amount == 15, "总数守恒")


func _check_instances(ctx: ScenarioContext) -> void:
	var service := Inventory.inventory_service
	var grid := ContainerData.new("equipment", 4, 2, ["VESSEL"])
	grid.vessel_kind = "COMBAT"
	var template := ContentDB.get_vessel(&"mei_you_deng_vessel")
	ctx.check(service.add_template(grid, template), "从模板发放第一件")
	ctx.check(service.add_template(grid, template), "从同一模板发放第二件")
	if grid.items.size() != 2:
		ctx.check(false, "应有两件独立魂器")
		return
	var a := grid.items[0] as SoulVesselData
	var b := grid.items[1] as SoulVesselData
	ctx.check(a != template and b != template and a != b, "发放不复用模板实例")
	ctx.check(a.contents != b.contents, "同模板魂器的内部容器彼此独立")
	ctx.equal(a.contents.get_owner_item(), a, "第一件容器归属")
	ctx.equal(b.contents.get_owner_item(), b, "第二件容器归属")
	grid.remove_item(a)
	var target := ContainerData.new("warehouse", 4, 2)
	ctx.check(service.add_instance(target, a), "接收已有物品")
	ctx.equal(target.find_item_data_by_grid(Vector2i.ZERO), a, "保留实例身份")
	ctx.check(not service.add_instance(target, a), "同一实例不重复入格")
	a.vessel_kind = "TOOL"
	ctx.check(not grid.can_fit(a), "角色栏拒绝工具魂器")


class PageSave:
	extends ContainerSaveParticipant

	func expected_containers() -> Array[String]:
		return [
			ContainerIds.warehouse_page(Warehouse.PAGE_COUNT - 2),
			ContainerIds.warehouse_page(Warehouse.PAGE_COUNT - 1),
		]
