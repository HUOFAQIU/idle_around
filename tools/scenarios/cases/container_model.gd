extends ScenarioCase


func case_name() -> StringName:
	return &"container_model"


func run(ctx: ScenarioContext) -> void:
	_check_grid(ctx)
	_check_stack(ctx)
	_check_ownership(ctx)
	_check_targets(ctx)


func _check_grid(ctx: ScenarioContext) -> void:
	ctx.equal(ContainerData.new().container_name, "Inventory", "默认名称不变")
	var grid := ContainerData.new("test", 3, 2, ["ITEM"])
	grid.max_items = 1
	var wide := ItemData.new()
	wide.columns = 2
	var at := Vector2i(1, 1)
	ctx.check(grid.try_add_to_grid(wide, Vector2i(2, 1)).is_empty(), "多格越界拒绝")
	ctx.check(grid.items.is_empty(), "失败不占格")
	ctx.equal(grid.try_add_to_grid(wide, at), [at, Vector2i(2, 1)], "按形状覆盖两格")
	ctx.equal(grid.find_item_data_by_grid(Vector2i(2, 1)), wide, "尾格指向同一物品")
	var other := ItemData.new()
	ctx.check(not grid.can_fit(other) and grid.add_item(other).is_empty(), "有空格仍受件数限制")
	ctx.equal(grid.drop_state_at(other, at, Vector2i.ZERO), ContainerData.DropState.SWAP, "满容量可替换")
	ctx.check(grid.remove_item(wide) and grid.can_fit(other), "移除释放容量")
	other.category = "MAP"
	ctx.check(not grid.can_fit(other) and grid.add_item(other).is_empty(), "类别不符拒绝")
	ctx.check(grid.find_item_data_by_grid(at) == null, "拒绝不改变格子")


func _check_stack(ctx: ScenarioContext) -> void:
	var grid := ContainerData.new("stack", 1, 1)
	grid.max_items = 1
	var stack := StackableData.new()
	var incoming := stack.duplicate() as StackableData
	grid.add_item(stack)
	var zero := Vector2i.ZERO
	ctx.equal(grid.drop_state_at(incoming, zero, zero), ContainerData.DropState.STACK, "同类未满可叠加")
	ctx.equal(stack.add_amount(2), 1, "达到上限后返回余量")
	ctx.equal(grid.drop_state_at(incoming, zero, zero), ContainerData.DropState.SWAP, "满堆只能交换")
	ctx.equal(grid.items.size(), 1, "预览不插入物品")


func _check_ownership(ctx: ScenarioContext) -> void:
	var outer := SoulVesselData.new()
	var inner := SoulVesselData.new()
	var first := outer.ensure_contents()
	var second := inner.ensure_contents()
	first.avilable_types = []
	second.avilable_types = []
	ctx.equal(first.get_owner_item(), outer, "内部容器可查持有者")
	ctx.check(first.add_item(outer).is_empty(), "即使无类别限制也禁止自包含")
	ctx.check(not first.add_item(inner).is_empty(), "构造合法的单向嵌套")
	ctx.check(not second.can_fit(outer), "后代容器不可接收祖先")
	ctx.check(second.try_add_to_grid(outer, Vector2i.ZERO).is_empty(), "指定位置也拒绝循环")
	ctx.check(second.items.is_empty() and first.has_item(inner), "拒绝后嵌套关系不变")


func _check_targets(ctx: ScenarioContext) -> void:
	var repo := ContainerRepository.new()
	var source := repo.add_container("source", 2, 2, [])
	var target := repo.add_container("target", 2, 2, [])
	repo.add_container("shop", 2, 2, [], true)
	ctx.equal(repo.get_inventories(), [source, target], "普通容器查询排除商店")
	repo.add_quick_move_relation("source", "target")
	ctx.equal(repo.get_quick_move_targets(source), [target], "快捷移动解析为目标实例")
	var detached := ContainerData.new("source", 2, 2)
	ctx.check(repo.get_quick_move_targets(detached).is_empty(), "同名独立容器不能借用注册关系")
	repo.remove_container("target")
	ctx.check(repo.get_quick_move_targets(source).is_empty(), "已注销目标不参与移动")
