extends ScenarioCase

const ZERO := Vector2i.ZERO
const RIGHT := Vector2i(2, 0)

var _events: Array[String] = []


func case_name() -> StringName:
	return &"equipment_adjustments"


func run(ctx: ScenarioContext) -> void:
	var grid := Equipment.vessel_grid()
	var bag := Warehouse.get_page_container(Warehouse.PAGE_COUNT - 1)
	if not grid.items.is_empty() or not bag.items.is_empty() or Inventory.has_moving_item():
		ctx.check(false, "测试需要空的角色栏、仓库末页和手持位")
		return
	Inventory.adjustment_started.connect(_started)
	Inventory.adjustment_finished.connect(_finished)
	_check_drag(ctx, grid, bag)
	grid.clear()
	bag.clear()
	_check_contents(ctx, grid, bag)
	grid.clear()
	bag.clear()
	_check_partial_stack(ctx, grid, bag)
	grid.clear()
	bag.clear()
	_check_quick(ctx, grid, bag)
	grid.clear()
	bag.clear()
	_check_load(ctx, grid)
	grid.clear()
	Inventory.adjustment_started.disconnect(_started)
	Inventory.adjustment_finished.disconnect(_finished)


func _started() -> void:
	_events.append("start")


func _finished(_quick: bool) -> void:
	_events.append("end")


func _lamp() -> SoulVesselData:
	return ContentDB.get_vessel(&"mei_you_deng_vessel").make_instance() as SoulVesselData


func _check_drag(ctx: ScenarioContext, grid: ContainerData, bag: ContainerData) -> void:
	var drag := Inventory.drag_controller
	var a := _lamp()
	var b := _lamp()
	var c := _lamp()
	bag.add_item(a)
	grid.add_item(b)
	grid.add_item(c)
	ctx.check(Equipment.is_combat_container(grid) and not Equipment.is_combat_container(bag), "角色栏归属")
	ctx.check(not Equipment.is_combat_container(a.ensure_contents()), "仓库内魂器不参战")
	ctx.check(Equipment.is_combat_container(b.ensure_contents()), "已装备魂器参战")
	Inventory.inventory_service.use_item_in(bag, ZERO)
	drag.pick_from_container(bag, ZERO, ZERO, 48)
	drag.drop_on_container(grid, Vector2i.LEFT)
	ctx.equal(_events, [], "发放、浏览、仓库拿起与非法目标均不触发")
	drag.drop_on_container(grid, ZERO)
	ctx.equal(_events, ["start"], "成功交换才触发开始")
	ctx.check(not Equipment.is_combat_container(b.contents), "换下立即脱离")
	ctx.check(Equipment.is_combat_container(a.contents), "换入立即生效")
	drag.drop_on_container(grid, RIGHT + drag.moving_item_offset)
	ctx.equal(_events, ["start"], "连续交换不重复开始")
	drag.drop_on_container(bag, drag.moving_item_offset)
	ctx.equal(_events, ["start", "end"], "最终放妥才结束")
	_events.clear()
	drag.pick_from_container(grid, ZERO, ZERO, 48)
	ctx.equal(_events, ["start"], "从角色栏拿起立即开始")
	drag.drop_on_container(grid, ZERO)
	drag.pick_from_container(grid, ZERO, ZERO, 48)
	drag.drop_on_container(grid, RIGHT * 2)
	ctx.equal(_events, ["start", "end", "start", "end"], "原样放回、同栏平移都完成")
	_events.clear()


func _check_contents(ctx: ScenarioContext, grid: ContainerData, bag: ContainerData) -> void:
	var drag := Inventory.drag_controller
	var lamp := _lamp()
	var tool := _lamp()
	tool.vessel_kind = "TOOL"
	bag.add_item(tool)
	ctx.check(not Equipment.is_combat_container(tool.ensure_contents()), "工具魂器不参战")
	grid.add_item(lamp)
	var inner := lamp.ensure_contents()
	ctx.check(not Equipment.is_combat_container(ContainerData.new(inner.container_name, 1, 1)), "同名无效")
	var soul := ContentDB.get_soul(&"bing_cha_ji_soul").make_instance()
	inner.add_item(soul)
	drag.pick_from_container(inner, ZERO, ZERO, 48)
	ctx.equal(_events, ["start"], "拿起已装备魂器内魂灵立即开始")
	inner.max_items = 1
	inner.add_item(ContentDB.get_soul(&"bing_cha_ji_soul").make_instance())
	ctx.check(not drag.cancel(), "来源满取消失败")
	ctx.equal(_events, ["start"], "取消失败继续等待")
	inner.clear()
	ctx.check(drag.cancel(), "腾出空间后恢复")
	ctx.equal(_events, ["start", "end"], "恢复成功完成")
	_events.clear()
	drag.pick_from_container(grid, ZERO, ZERO, 48)
	drag.drop_on_container(bag, RIGHT)
	ctx.check(not Equipment.is_combat_container(inner), "卸下后原内部容器不再参战")
	_events.clear()
	drag.pick_from_container(inner, ZERO, ZERO, 48)
	drag.drop_on_container(tool.contents, ZERO)
	ctx.equal(_events, [], "未装备魂器之间移动无通知")
	drag.pick_from_container(bag, RIGHT, ZERO, 48)
	drag.drop_on_container(grid, ZERO)
	ctx.check(Equipment.is_combat_container(inner), "重新装备恢复归属")
	_events.clear()
	drag.pick_from_container(tool.contents, ZERO, ZERO, 48)
	drag.drop_on_container(inner, ZERO)
	ctx.equal(_events, ["start", "end"], "装入已装备魂器触发一次")
	_events.clear()


func _check_partial_stack(ctx: ScenarioContext, grid: ContainerData, bag: ContainerData) -> void:
	var lamp := _lamp()
	grid.add_item(lamp)
	var inner := lamp.ensure_contents()
	# why: 现有魂灵不堆叠，用符合容器类型限制的测试堆验证余量通知。
	var stack := StackableData.new()
	stack.category = "SOUL"
	stack.stack_size = 10
	stack.current_amount = 8
	var target := stack.duplicate() as StackableData
	bag.add_item(stack)
	inner.add_item(target)
	var drag := Inventory.drag_controller
	drag.pick_from_container(bag, ZERO, ZERO, 48)
	drag.drop_on_container(inner, ZERO)
	ctx.check(target.current_amount == 10 and stack.current_amount == 6, "部分堆叠保留余量")
	ctx.equal(_events, ["start"], "部分写入已装备魂器开始调整")
	drag.drop_on_container(inner, ZERO)
	ctx.equal(_events, ["start"], "满堆不重复触发")
	ctx.check(drag.cancel(), "余量回到来源")
	ctx.equal(_events, ["start", "end"], "余量归位才完成调整")
	_events.clear()


func _check_quick(ctx: ScenarioContext, grid: ContainerData, bag: ContainerData) -> void:
	bag.add_item(_lamp())
	ctx.check(not Inventory.quick_move_from(bag, ZERO), "关闭的目标不可快捷移入")
	ctx.equal(_events, [], "快捷操作失败无通知")
	Inventory.opened_containers.append(grid.container_name)
	Inventory.opened_containers.append(bag.container_name)
	ctx.check(Inventory.quick_move_from(bag, ZERO), "快捷装备")
	ctx.check(Inventory.quick_move_from(grid, ZERO), "快捷卸下")
	ctx.equal(_events, ["end", "end"], "快捷操作只报告完成")
	Inventory.opened_containers.erase(grid.container_name)
	Inventory.opened_containers.erase(bag.container_name)
	_events.clear()


func _check_load(ctx: ScenarioContext, grid: ContainerData) -> void:
	var lamp := _lamp()
	var old := lamp.ensure_contents()
	Inventory.inventory_service.add_instance(grid, lamp)
	var save := GridSave.new()
	var doc := {}
	save.collect_into(doc)
	save.apply_from({}, false)
	ctx.check(not Equipment.is_combat_container(old), "空档不保留旧归属")
	save.apply_from(doc, true)
	var restored := Equipment.vessel_at(0)
	ctx.check(restored != null and restored != lamp, "读档重建实例")
	if restored != null:
		ctx.check(Equipment.is_combat_container(restored.ensure_contents()), "读档后新实例参战")
	ctx.check(not Equipment.is_combat_container(old), "旧实例仍不参战")
	ctx.equal(_events, [], "系统发放、读档均无通知")


class GridSave extends ContainerSaveParticipant:
	func expected_containers() -> Array[String]:
		return [ContainerIds.VESSEL_GRID]
