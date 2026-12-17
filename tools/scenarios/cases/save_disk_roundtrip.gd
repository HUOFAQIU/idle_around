extends ScenarioCase

const DiskProbe = preload("res://scripts/save/testing/disk_save_probe.gd")
const SLOT: int = DiskProbe.SLOT


func case_name() -> StringName:
	return &"save_disk_roundtrip"


func run(ctx: ScenarioContext) -> void:
	if not DiskProbe.is_isolated():
		ctx.check(false, "拒绝写盘：请通过 tools/check.sh 在隔离的临时目录中运行")
		return
	if not DiskProbe.slot_is_empty():
		ctx.check(false, "隔离测试槽已有文件，拒绝覆盖")
		return
	var storage := DiskSaveStorage.new()
	var pipeline := SavePipeline.new(storage, [DetachedOnly.new()])
	_check_files(ctx, pipeline)
	ctx.check(storage.delete(SLOT), "清理隔离测试槽")


func _check_files(ctx: ScenarioContext, pipeline: SavePipeline) -> void:
	var original := _collect_drag(ctx, pipeline)
	if original.is_empty():
		return
	ctx.check(pipeline.save_document(SLOT, original), "写入含手持魂器的第一版存档")
	var first := DiskProbe.primary_bytes()
	ctx.check(not first.is_empty(), "主档实际落盘")
	ctx.check(pipeline.save(SLOT, 20.0), "写入第二版并轮换备份")
	var second := DiskProbe.primary_bytes()
	ctx.check(not second.is_empty() and first != second, "两次写入内容不同")
	ctx.equal(DiskProbe.backup_bytes(), first, "备份等于第一版")
	_check_temp_failure(ctx, pipeline, first, second)
	_check_recovery(ctx, pipeline, first)
	_check_publish_failure(ctx)


func _collect_drag(ctx: ScenarioContext, pipeline: SavePipeline) -> Dictionary:
	var drag := Inventory.drag_controller
	if drag.is_dragging():
		ctx.check(false, "测试开始时已有手持物")
		return {}
	var lamp := ContentDB.get_vessel(&"mei_you_deng_vessel").make_instance() as SoulVesselData
	var soul := ContentDB.get_soul(&"bing_cha_ji_soul").make_instance() as SoulData
	soul.emotions = {&"damage": 100}
	var contents := lamp.ensure_contents()
	ctx.check(not contents.try_add_to_grid(soul, Vector2i(2, 0)).is_empty(), "魂灵放入指定列")
	var source := ContainerData.new("disk_test", 4, 2)
	source.add_item(lamp)
	if not drag.pick_from_container(source, Vector2i.ZERO, Vector2i.ZERO, 48):
		ctx.check(false, "无法拿起测试魂器")
		return {}
	var document := pipeline.collect(10.0)
	ctx.check(drag.cancel(), "收集手持记录后恢复来源容器")
	return document


func _check_temp_failure(
		ctx: ScenarioContext, pipeline: SavePipeline, backup: PackedByteArray, primary: PackedByteArray
) -> void:
	if DiskProbe.block_temp() != OK:
		ctx.check(false, "无法用同名目录阻止临时文件创建")
		return
	ctx.check(not pipeline.save(SLOT, 30.0), "临时文件无法打开时保存必须失败")
	ctx.equal(DiskProbe.unblock_temp(), OK, "移除测试阻挡目录")
	ctx.equal(DiskProbe.primary_bytes(), primary, "主档逐字节不变")
	ctx.equal(DiskProbe.backup_bytes(), backup, "备份逐字节不变")
	var result := pipeline.load(SLOT)
	ctx.check(not result.write_back and result.data.get(SaveDocument.KEY_PLAY_TIME) == 20, "原主档仍可加载")


func _check_recovery(ctx: ScenarioContext, pipeline: SavePipeline, first: PackedByteArray) -> void:
	if not DiskProbe.corrupt_primary():
		ctx.check(false, "无法构造损坏的测试主档")
		return
	var result := pipeline.load(SLOT)
	ctx.check(result.keep_backup and result.write_back, "主档损坏后使用备份并要求保留备份")
	ctx.equal(result.data.get(SaveDocument.KEY_PLAY_TIME), 10.0, "回退到第一版")
	_check_items(ctx, pipeline, result.data)
	ctx.check(pipeline.save_document(SLOT, result.data, result.keep_backup), "从备份重建主档")
	ctx.equal(DiskProbe.quarantined_text(), "{", "隔离损坏文件")
	ctx.equal(DiskProbe.backup_bytes(), first, "恢复保留完整备份")
	ctx.equal(pipeline.load(SLOT).data, result.data, "重建后的主档可读")


func _check_items(ctx: ScenarioContext, pipeline: SavePipeline, data: Dictionary) -> void:
	var previous := Warehouse.get_all_items()
	pipeline.apply(data, true)
	var count: int = 0
	for item in Warehouse.get_all_items():
		if previous.has(item):
			continue
		count += 1
		Warehouse.get_page_container(Warehouse.find_item_page(item)).remove_item(item)
		var lamp := item as SoulVesselData
		ctx.check(lamp != null and lamp.content_id == &"mei_you_deng_vessel", "手持魂器回到仓库")
		if lamp == null:
			continue
		var contents := lamp.ensure_contents()
		ctx.equal(contents.items.size(), 1, "内部魂灵无重复")
		var soul := contents.find_item_data_by_grid(Vector2i(2, 0)) as SoulData
		ctx.check(soul != null and soul.content_id == &"bing_cha_ji_soul", "嵌套位置与模板保留")
		if soul != null:
			ctx.equal(soul.emotions, {&"damage": 100}, "嵌套魂灵属性保留")
	ctx.equal(count, 1, "手持物只恢复一次")


func _check_publish_failure(ctx: ScenarioContext) -> void:
	var storage := DiskProbe.new()
	ctx.check(storage.write(SLOT, SaveDocument.build(35.0)), "为最终改名失败准备独立的主档")
	var primary := DiskProbe.primary_bytes()
	ctx.check(not primary.is_empty() and primary != DiskProbe.backup_bytes(), "主档与旧备份可区分")
	storage.lose_temp_after_rotation = true
	ctx.check(not storage.write(SLOT, SaveDocument.build(40.0)), "临时文件消失时不能报告成功")
	ctx.check(storage.injected, "故障发生在原主档已轮换之后")
	ctx.equal(DiskProbe.primary_bytes(), primary, "最终改名失败后回滚原主档，字节完全一致")
	ctx.equal(storage.read_primary(SLOT).get(SaveDocument.KEY_PLAY_TIME), 35.0, "回滚主档仍可解析")


class DetachedOnly:
	extends ContainerSaveParticipant

	func expected_containers() -> Array[String]:
		return []
