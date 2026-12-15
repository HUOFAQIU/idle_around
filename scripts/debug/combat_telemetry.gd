extends Node

signal event_recorded(event: Dictionary)
signal run_started(run_id: int)
signal run_ended(run_id: int)

const MAX_EVENTS_DEFAULT: int = 5000
const FILE_FLUSH_EVERY: int = 50
const TRIM_RATIO: float = 0.1
const BinderScript = preload("res://scripts/debug/combat_telemetry_binder.gd")
const QueryScript = preload("res://scripts/debug/combat_telemetry_query.gd")

var enabled: bool = true
var show_colliders: bool = false
var show_damage_numbers: bool = true
var record_detail_globally: bool = false
var record_to_file: bool = false
var max_events: int = MAX_EVENTS_DEFAULT

var events: Array[Dictionary] = []
var dropped_events: int = 0
var current_run_id: int = 0
var current_battle: BattleManager
var watch_unit_id: int = 0

var _seq: int = 0
var _binder: BinderScript
var _file: FileAccess
var _file_path: String = ""
var _file_lines: int = 0
var _run_started_msec: int = 0


func _init() -> void:
	_binder = BinderScript.new(record, is_unit_detailed, func() -> int: return watch_unit_id)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func begin_run(run_id: int, battle: BattleManager, loadout: Array[SoulRuntime] = []) -> void:
	current_run_id = run_id
	current_battle = battle
	watch_unit_id = 0
	_run_started_msec = Time.get_ticks_msec()
	var souls: Array[Dictionary] = []
	for entry in loadout:
		if entry != null:
			souls.append({
				"name": entry.soul.item_name if entry.soul != null else "?",
				"vessel": (
						entry.slot.vessel.item_name
						if entry.slot != null and entry.slot.vessel != null
						else (entry.slot.container_name if entry.slot != null else "")
				),
				"column": entry.slot.column if entry.slot != null else -1,
			})
	record(CombatTelemetrySchema.BATTLE, "start", {"souls": souls, "enemy_count": battle.enemy_count()})
	if record_to_file:
		_open_file()
	run_started.emit(run_id)


func end_run(reason: String = "") -> void:
	if current_run_id == 0:
		return
	record(CombatTelemetrySchema.BATTLE, "end", {"reason": reason})
	var run_id := current_run_id
	_close_file()
	current_battle = null
	current_run_id = 0
	_binder.clear()
	run_ended.emit(run_id)


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		_close_file()
	elif record_to_file and current_run_id != 0 and _file == null:
		_open_file()


func set_record_to_file(value: bool) -> void:
	record_to_file = value
	if record_to_file and current_run_id != 0 and _file == null:
		_open_file()
	elif not record_to_file:
		_close_file()


func get_record_path() -> String:
	return _file_path


func record(
		category: String,
		type: String,
		fields: Dictionary = {},
		importance: String = CombatTelemetrySchema.IMPORTANT
) -> Dictionary:
	if not enabled:
		return {}
	if importance == CombatTelemetrySchema.DETAIL and not record_detail_globally:
		if watch_unit_id == 0 or not QueryScript.raw_detail_matches_watch(fields, watch_unit_id):
			return {}

	var event: Dictionary = fields.duplicate()
	QueryScript.normalize_units(event)
	QueryScript.normalize_trace(event)

	if importance == CombatTelemetrySchema.DETAIL and not QueryScript.detail_allowed(
			event, record_detail_globally, watch_unit_id
	):
		return {}

	_seq += 1
	event["seq"] = _seq
	event["run_id"] = current_run_id
	event["frame"] = Engine.get_process_frames()
	event["t"] = _elapsed()
	event["category"] = category
	event["type"] = type
	event["importance"] = importance
	var color: Color = event.get("color", CombatTelemetrySchema.category_color(category))
	event["color"] = "#" + color.to_html(false)

	events.append(event)
	if events.size() > max_events:
		_trim_events()

	_write_event(event)

	event_recorded.emit(event)
	return event


func _write_event(event: Dictionary) -> void:
	if _file != null:
		_file.store_line(JSON.stringify(event))
		_file_lines += 1
		if _file_lines % FILE_FLUSH_EVERY == 0:
			_file.flush()


func is_unit_detailed(unit: BattleUnit) -> bool:
	if unit == null:
		return record_detail_globally
	return (
			unit.team == BattleUnit.Team.PLAYER
			or record_detail_globally
			or unit.get_instance_id() == watch_unit_id
	)


func watch_unit(unit: BattleUnit) -> void:
	watch_unit_id = unit.get_instance_id() if unit != null and is_instance_valid(unit) else 0
	if unit != null and is_instance_valid(unit):
		bind_unit(unit)
		for runtime in unit.loadout:
			if runtime != null and runtime.ability != null:
				bind_ability(runtime.ability, unit, runtime)


func bind_unit(unit: BattleUnit) -> void:
	_binder.bind_unit(unit)


func bind_ability(ability: CombatAbility, unit: BattleUnit, runtime: SoulRuntime) -> void:
	_binder.bind_ability(ability, unit, runtime)


func query(filter: Dictionary = {}, limit: int = 1000) -> Array[Dictionary]:
	return QueryScript.query(events, filter, limit)


func get_trace_chain(trace_id: int) -> Array[Dictionary]:
	return QueryScript.get_trace_chain(events, trace_id)


func export_jsonl(path: String = "") -> String:
	return QueryScript.export_jsonl(events, {
		"meta": true,
		"run_id": current_run_id,
		"exported_msec": Time.get_ticks_msec(),
		"event_count": events.size(),
		"dropped_events": dropped_events,
		"max_events": max_events,
	}, path)


func clear() -> void:
	events.clear()
	_seq = 0
	dropped_events = 0


func get_stats() -> Dictionary:
	return {
		"enabled": enabled,
		"run_id": current_run_id,
		"events": events.size(),
		"max_events": max_events,
		"dropped_events": dropped_events,
		"detail_globally": record_detail_globally,
		"record_to_file": record_to_file,
		"record_path": _file_path,
		"watch_unit_id": watch_unit_id,
		"counts": QueryScript.category_counts(events),
	}


func _trim_events() -> void:
	var trim := maxi(int(ceil(float(max_events) * TRIM_RATIO)), 1)
	trim = mini(trim, events.size())
	var remaining: Array[Dictionary] = []
	remaining.assign(events.slice(trim))
	events = remaining
	dropped_events += trim


func _elapsed() -> float:
	if current_battle != null and is_instance_valid(current_battle) and current_battle.is_running:
		return current_battle.elapsed_seconds()
	return (Time.get_ticks_msec() - _run_started_msec) / 1000.0 if _run_started_msec > 0 else 0.0


func _ensure_debug_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://debug"))


func _open_file() -> void:
	_close_file()
	_ensure_debug_dir()
	_file_path = "user://debug/combat_%s_run%d.jsonl" % [
		Time.get_datetime_string_from_system().replace(":", "-"),
		current_run_id,
	]
	_file = FileAccess.open(_file_path, FileAccess.WRITE)
	_file_lines = 0
	if _file == null:
		push_warning("CombatTelemetry：无法打开录制文件 %s" % _file_path)
	else:
		_file_path = ProjectSettings.globalize_path(_file_path)


func _close_file() -> void:
	if _file != null:
		_file.flush()
		_file.close()
		_file = null
	_file_lines = 0
