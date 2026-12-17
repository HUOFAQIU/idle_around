class_name ContainerSaveParticipant extends SaveParticipant

const ContainerSpecsScript: GDScript = preload("res://scripts/state/container_specs.gd")

var _restore_count: int = 0
var _orphaned_records: Array[Dictionary] = []
var _mark_dirty: Callable


func expected_containers() -> Array[String]:
	return ContainerSpecsScript.persistent_container_names()


func missing_containers() -> Array[String]:
	var missing: Array[String] = []
	for container_name in expected_containers():
		if not ContainerRepository.instance.has_inventory(container_name):
			missing.append(container_name)
	return missing


func containers_ready() -> bool:
	return missing_containers().is_empty()


func missing_dependencies() -> Array[String]:
	return missing_containers()


func block_load_reason() -> String:
	if Inventory.has_moving_item():
		return "正在拖拽物品，先放下再操作"
	return ""


func prepare_load() -> void:
	SoulRuntimeDB.clear()


func after_load() -> void:
	Inventory.sig_inv_refresh.emit()


func bind_dirty_signals(mark_dirty: Callable) -> void:
	_mark_dirty = mark_dirty
	if not Inventory.sig_inv_item_added.is_connected(_on_inv_item_added):
		Inventory.sig_inv_item_added.connect(_on_inv_item_added)
	if not Inventory.sig_inv_item_removed.is_connected(_on_inv_item_removed):
		Inventory.sig_inv_item_removed.connect(_on_inv_item_removed)
	if not Inventory.sig_inv_item_updated.is_connected(_on_inv_item_updated):
		Inventory.sig_inv_item_updated.connect(_on_inv_item_updated)
	if not Inventory.sig_inv_refresh.is_connected(_on_inv_refresh):
		Inventory.sig_inv_refresh.connect(_on_inv_refresh)


func _on_inv_item_added(_inv_name: String, _item_data: ItemData, _grids: Array[Vector2i]) -> void:
	if _mark_dirty.is_valid():
		_mark_dirty.call(false)


func _on_inv_item_removed(_inv_name: String, _item_data: ItemData) -> void:
	if _mark_dirty.is_valid():
		_mark_dirty.call(false)


func _on_inv_item_updated(_inv_name: String, _grid_id: Vector2i) -> void:
	if _mark_dirty.is_valid():
		_mark_dirty.call(false)


func _on_inv_refresh() -> void:
	if _mark_dirty.is_valid():
		_mark_dirty.call(false)


func get_orphaned_records() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in _orphaned_records:
		result.append(entry.duplicate(true))
	return result


func collect_into(document: Dictionary) -> void:
	var containers := {}
	for inv_name in expected_containers():
		var container := ContainerRepository.instance.get_container(inv_name)
		if container == null:
			continue
		var records := SaveCodec.encode_container(container)
		if not records.is_empty():
			containers[inv_name] = records
	document[SaveDocument.KEY_CONTAINERS] = containers

	var detached: Array[Dictionary] = []
	if Inventory.has_moving_item():
		var record := SaveCodec.encode_item(Inventory.drag_controller.moving_item)
		if not record.is_empty():
			detached.append(record)
	document[SaveDocument.KEY_DETACHED] = detached

	if not _orphaned_records.is_empty():
		var orphaned: Array[Dictionary] = []
		for entry in _orphaned_records:
			orphaned.append(entry.duplicate(true))
		document[SaveDocument.KEY_ORPHANED] = orphaned


func apply_from(document: Dictionary, _has_disk_data: bool) -> bool:
	_orphaned_records = _read_orphaned_records(document)
	_restore_count = _orphaned_records.size()
	_clear_containers()
	_apply_containers(document)
	return false


func finish_load() -> bool:
	var remaining: Array[Dictionary] = []
	var restored_any := false
	var index: int = 0
	for entry in _orphaned_records:
		if index >= _restore_count:
			remaining.append(entry)
			index += 1
			continue
		index += 1
		var record: Variant = entry.get("record", {})
		if not record is Dictionary:
			remaining.append(entry)
			continue
		var record_data := record as Dictionary
		var missing: Array[Dictionary] = []
		var item := SaveCodec.decode_item(record_data, missing)
		if item == null:
			remaining.append(entry)
			continue
		var container_name := String(entry.get("container", ""))
		if _try_restore_item(item, record_data, container_name):
			_append_missing(missing, remaining)
			restored_any = true
			continue
		remaining.append(entry)
	_orphaned_records = remaining
	return restored_any


func _clear_containers() -> void:
	for inv_name in expected_containers():
		var container := ContainerRepository.instance.get_container(inv_name)
		if container != null:
			container.clear()


func _apply_containers(data: Dictionary) -> void:
	var containers_data: Variant = data.get(SaveDocument.KEY_CONTAINERS, {})
	if containers_data is Dictionary:
		for key in containers_data:
			var container_name := String(key)
			var records: Variant = containers_data[key]
			var container := ContainerRepository.instance.get_container(container_name)
			if container == null:
				if records is Array:
					var preserved := _preserve_unknown_container(container_name, records as Array)
					push_warning("存档：容器不存在 %s，已保留 %d 件物品到 orphaned" % [container_name, preserved])
				else:
					push_warning("存档：容器不存在 %s，且数据格式不对，已跳过" % container_name)
				continue
			if not records is Array:
				push_warning("存档：%s 的数据格式不对" % container_name)
				continue
			_apply_container(container, records)
	_restore_detached_items(data)


func _restore_detached_items(data: Dictionary) -> void:
	var detached: Variant = data.get(SaveDocument.KEY_DETACHED, [])
	if detached is Array:
		for record in detached:
			if not record is Dictionary:
				continue
			var record_data := record as Dictionary
			var missing: Array[Dictionary] = []
			var item := SaveCodec.decode_item(record_data, missing)
			if item == null:
				_orphaned_records.append(_make_orphaned_entry("", record_data))
				continue
			if not Warehouse.add_item_instance(item):
				_orphaned_records.append(_make_orphaned_entry("", record_data))
				push_warning("存档：拖拽中的物品无法放回仓库，已保留到 orphaned")
			else:
				_append_missing(missing, _orphaned_records)


func _preserve_unknown_container(container_name: String, records: Array) -> int:
	var preserved: int = 0
	for record in records:
		if record is Dictionary:
			_orphaned_records.append(_make_orphaned_entry(container_name, record))
			preserved += 1
	return preserved


func _apply_container(container: ContainerData, records: Array) -> void:
	var valid: Array[Dictionary] = []
	for record in records:
		if record is Dictionary:
			valid.append(record)
	valid.sort_custom(SaveCodec.sort_records)
	for record in valid:
		var record_data := record as Dictionary
		var missing: Array[Dictionary] = []
		var item := SaveCodec.decode_item(record_data, missing)
		if item == null:
			_orphaned_records.append(_make_orphaned_entry(container.container_name, record_data))
			continue
		var anchor := SaveCodec.anchor_from_record(record_data)
		if not container.try_add_to_grid(item, anchor).is_empty():
			_append_missing(missing, _orphaned_records)
			continue
		if not container.add_item(item).is_empty():
			_append_missing(missing, _orphaned_records)
			push_warning("存档：%s 的「%s」无法放回原格 %s，已放到第一个空位" % [container.container_name, item.item_name, anchor])
			continue
		if Warehouse.add_item_instance(item):
			_append_missing(missing, _orphaned_records)
			push_warning("存档：%s 的「%s」放不下，已转入仓库" % [container.container_name, item.item_name])
			continue
		_orphaned_records.append(_make_orphaned_entry(container.container_name, record_data))
		push_warning("存档：物品无处安放，已保留到 orphaned：%s" % item.item_name)


func _make_orphaned_entry(container_name: String, record: Dictionary) -> Dictionary:
	return {
		"container": container_name,
		"record": record.duplicate(true),
	}


func _append_missing(missing: Array[Dictionary], target: Array[Dictionary]) -> void:
	for record in missing:
		if record is Dictionary:
			target.append(_make_orphaned_entry("", record as Dictionary))


func _read_orphaned_records(data: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw: Variant = data.get(SaveDocument.KEY_ORPHANED, [])
	if not raw is Array:
		return result
	for entry in raw:
		if entry is Dictionary:
			result.append((entry as Dictionary).duplicate(true))
	return result


func _try_restore_item(item: ItemData, record: Dictionary, container_name: String) -> bool:
	if not container_name.is_empty():
		var container := ContainerRepository.instance.get_container(container_name)
		if container != null:
			var anchor := SaveCodec.anchor_from_record(record)
			if not container.try_add_to_grid(item, anchor).is_empty():
				return true
			if not container.add_item(item).is_empty():
				push_warning("存档：缺失内容「%s」已恢复到 %s 的空位" % [item.item_name, container_name])
				return true
	if Warehouse.add_item_instance(item):
		push_warning("存档：缺失内容「%s」已放回仓库" % item.item_name)
		return true
	return false
