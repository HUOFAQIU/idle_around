extends RefCounted

const MemorySaveStorageScript = preload("res://scripts/save/testing/memory_save_storage.gd")
const FakeSaveParticipantScript = preload("res://scripts/save/testing/fake_save_participant.gd")
const SavePipelineScript = preload("res://scripts/save/save_pipeline.gd")
const SaveLoadResultScript = preload("res://scripts/save/save_load_result.gd")


static func save_now() -> bool:
	return SaveManager.save_now()


static func load_save_slot(slot: int) -> bool:
	return GameFlow.request_load_slot(slot)


static func load_save_slot_direct(slot: int) -> bool:
	return SaveManager.load_slot(slot)


static func new_game(character_id: StringName = &"little_nun") -> bool:
	GameFlow.request_new_game()
	if GameFlow.get_state() != GameFlow.State.CHARACTER_SELECT:
		return false
	return GameFlow.create_new_game(character_id)


static func delete_save_slot(slot: int) -> bool:
	return SaveManager.delete_slot(slot)


static func has_save() -> bool:
	return SaveManager.has_any_save()


static func get_save_slots() -> Array[Dictionary]:
	return GameFlow.get_slot_summaries()


static func get_active_slot() -> int:
	return SaveManager.get_active_slot()


static func get_game_flow_state() -> Dictionary:
	return GameFlow.get_state_snapshot()


static func get_save_path(slot: int) -> String:
	return SaveManager.get_save_path(slot)


static func get_save_status() -> Dictionary:
	return SaveManager.get_save_status()


static func dump_save() -> Dictionary:
	return SaveManager.collect_save_data()


static func check_save_pipeline() -> Dictionary:
	var storage: MemorySaveStorage = MemorySaveStorageScript.new()
	var participant: FakeSaveParticipant = FakeSaveParticipantScript.new(
			"fake_section", {"amount": 7})
	var participants: Array[SaveParticipant] = [participant]
	var pipeline: SavePipeline = SavePipelineScript.new(storage, participants)
	var checks: Array[Dictionary] = []

	_check_round_trip(checks, pipeline, storage, participant)

	_check_recovery(checks, pipeline, storage)

	_check_migration_and_mods(checks, pipeline, storage)

	_check_slot_summaries(checks, pipeline)

	_check_map_recovery(checks)

	var passed := true
	for check in checks:
		if not bool(check["passed"]):
			passed = false
	return {"ok": passed, "checks": checks}


static func _check_round_trip(
		checks: Array[Dictionary],
		pipeline: SavePipeline,
		storage: MemorySaveStorage,
		participant: FakeSaveParticipant
) -> void:
	var write_ok: bool = pipeline.save(0, 12.5, {"character_id": &"test", "display_name": "测试"})
	var saved: Dictionary = storage.read_primary(0)
	var saved_section: Dictionary = saved.get("fake_section", {})
	_check(checks, "写档", write_ok
			and int(saved.get(SaveDocument.KEY_VERSION, 0)) == SaveDocument.VERSION
			and int(saved_section.get("amount", 0)) == 7
			and participant.collect_count == 1,
			{"version": saved.get(SaveDocument.KEY_VERSION, 0)})

	var result: SaveLoadResult = pipeline.load(0)
	var applied: bool = pipeline.apply(result.data, true)
	var applied_section: Dictionary = participant.last_document.get("fake_section", {})
	_check(checks, "读档与 apply",
			result.status == SaveLoadResultScript.Status.LOADED
			and participant.apply_count == 1
			and participant.finish_count == 1
			and participant.last_has_disk_data
			and int(applied_section.get("amount", 0)) == 7
			and not applied,
			{"status": result.status})

	participant.finish_write_back = true
	var finish_write_back: bool = pipeline.apply(result.data, true)
	participant.finish_write_back = false
	_check(checks, "finish_load 回写",
			finish_write_back and participant.finish_count == 2)


static func _check_recovery(
		checks: Array[Dictionary],
		pipeline: SavePipeline,
		storage: MemorySaveStorage
) -> void:
	storage.seed(1, {}, SaveDocument.build(3.0, {"character_id": &"bak"}))
	var backup_result: SaveLoadResult = pipeline.load(1)
	_check(checks, "备份回退",
			backup_result.status == SaveLoadResultScript.Status.LOADED
			and backup_result.write_back
			and backup_result.keep_backup
			and not backup_result.read_only)

	var future := SaveDocument.build(0.0, {})
	future[SaveDocument.KEY_VERSION] = SaveDocument.VERSION + 1
	storage.seed(2, future)
	var future_result: SaveLoadResult = pipeline.load(2)
	_check(checks, "版本过高只读",
			future_result.status == SaveLoadResultScript.Status.LOADED
			and future_result.read_only
			and not future_result.write_back)

	storage.seed(3, {SaveDocument.KEY_VERSION: 1, SaveDocument.KEY_PLAY_TIME: 4.0})
	var legacy: SaveLoadResult = pipeline.load(3)
	_check(checks, "不可迁移旧版本拒绝", legacy.status == SaveLoadResultScript.Status.EMPTY)


static func _check_migration_and_mods(
		checks: Array[Dictionary],
		pipeline: SavePipeline,
		storage: MemorySaveStorage
) -> void:
	storage.seed(4, {
		SaveDocument.KEY_VERSION: 2,
		SaveDocument.KEY_PLAY_TIME: 9.0,
		SaveDocument.KEY_PLAYER: {"character_id": &"little_nun"},
	})
	var migrated: SaveLoadResult = pipeline.load(4)
	_check(checks, "v2 自动迁移到最新",
			migrated.status == SaveLoadResultScript.Status.LOADED
			and migrated.migrated_from == 2
			and migrated.write_back
			and migrated.keep_backup
			and SaveDocument.version_of(migrated.data) == SaveDocument.VERSION)

	var with_missing_mod := SaveDocument.build(5.0, {}, [{"id": "nonexistent_mod", "version": "1.0.0"}])
	storage.seed(5, with_missing_mod)
	var mod_result: SaveLoadResult = pipeline.load(5)
	_check(checks, "缺失 Mod 检测",
			mod_result.status == SaveLoadResultScript.Status.LOADED
			and mod_result.missing_mods.has("nonexistent_mod"),
			mod_result.missing_mods)


static func _check_slot_summaries(checks: Array[Dictionary], pipeline: SavePipeline) -> void:
	var slot_flags := ""
	var summaries := pipeline.summaries()
	for summary in summaries:
		slot_flags += "1" if bool(summary["occupied"]) else "0"
	_check(checks, "槽位摘要与兼容性",
			slot_flags == "111111"
			and not bool(summaries[3]["compatible"])
			and bool(summaries[4]["needs_migration"]),
			slot_flags)

	var single_summary := pipeline.summary(0)
	_check(checks, "单槽摘要一致",
			bool(single_summary.get("occupied", false))
			and int(single_summary.get("version", 0)) == SaveDocument.VERSION)

	pipeline.set_read_only(true)
	var blocked_write := pipeline.save(0, 99.0, {})
	pipeline.set_read_only(false)
	_check(checks, "只读模式禁止写盘", not blocked_write)


static func _check_map_recovery(checks: Array[Dictionary]) -> void:
	var saved_board_state := MapBoard.export_stone_state()
	MapBoard.restore([], null, {
		"unlocked": ["quantity_stone", "mod_a:ghost_stone"],
		"slots": ["quantity_stone", "mod_a:ghost_stone", ""],
		"total_kills": 120,
		"boss_kills": 1,
	})
	var exported_stones := MapBoard.export_stone_state()
	var exported_unlocked: Array = exported_stones.get("unlocked", [])
	var exported_slots: Array = exported_stones.get("slots", [])
	MapBoard.restore([], null, saved_board_state)
	_check(checks, "未知修饰石无损保留",
			exported_unlocked.has("mod_a:ghost_stone")
			and exported_slots.size() >= 2
			and String(exported_slots[1]) == "mod_a:ghost_stone",
			exported_stones)

	var mb_participant := MapBoardSaveParticipant.new()
	var saved_board_for_orphan := MapBoard.export_stone_state()
	var orphan_doc := SaveDocument.empty()
	orphan_doc[SaveDocument.KEY_MAP_BOARD] = {
		"slots": [],
		"pending": null,
		"orphaned": [{
			"slot": 0,
			"pending": false,
			"record": {"kind": SaveCodec.KIND_MAP, "id": "forest_map", "name": "森林"},
		},],
		"stones": {},
	}
	var orphan_write_back := mb_participant.apply_from(orphan_doc, true)
	var restored_map := MapBoard.get_slot(0)
	MapBoard.restore([], null, saved_board_for_orphan)
	_check(checks, "地图孤儿恢复触发回写",
			orphan_write_back and restored_map != null and mb_participant.get_orphaned_records().is_empty())


static func _check(
		checks: Array[Dictionary],
		name: String,
		passed: bool,
		detail: Variant = "",
) -> void:
	checks.append({"name": name, "passed": passed, "detail": detail})
