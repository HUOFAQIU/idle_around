class_name CombatTelemetryQuery extends RefCounted


static func query(
		events: Array[Dictionary],
		filter: Dictionary = {},
		limit: int = 1000
) -> Array[Dictionary]:
	var matched: Array[Dictionary] = []
	for event in events:
		if matches_filter(event, filter):
			matched.append(event)
	if limit > 0 and matched.size() > limit:
		return matched.slice(matched.size() - limit)
	return matched


static func get_trace_chain(events: Array[Dictionary], trace_id: int) -> Array[Dictionary]:
	if trace_id <= 0:
		return []
	var root_id := trace_id
	for event in events:
		if int(event.get("trace_id", 0)) == trace_id:
			root_id = int(event.get("root_trace_id", trace_id))
			break
	var chain: Array[Dictionary] = []
	for event in events:
		var event_trace := int(event.get("trace_id", 0))
		var event_root := int(event.get("root_trace_id", 0))
		if event_trace == root_id or event_root == root_id:
			chain.append(event)
	chain.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("seq", 0)) < int(b.get("seq", 0)))
	return chain


static func category_counts(events: Array[Dictionary]) -> Dictionary:
	var counts: Dictionary = {}
	for event in events:
		var category := String(event.get("category", "?"))
		counts[category] = int(counts.get(category, 0)) + 1
	return counts


static func normalize_units(event: Dictionary) -> void:
	if event.has("actor_unit"):
		event["actor"] = CombatTelemetrySchema.unit_info(event["actor_unit"])
		event.erase("actor_unit")
	if event.has("target_unit"):
		event["target"] = CombatTelemetrySchema.unit_info(event["target_unit"])
		event.erase("target_unit")
	if event.has("unit_unit"):
		event["unit"] = CombatTelemetrySchema.unit_info(event["unit_unit"])
		event.erase("unit_unit")


static func normalize_trace(event: Dictionary) -> void:
	if not event.has("trace"):
		return
	var trace: Variant = event["trace"]
	event.erase("trace")
	if trace is CombatTrace:
		var combat_trace := trace as CombatTrace
		event["trace_id"] = combat_trace.id
		event["parent_trace_id"] = combat_trace.parent_id
		event["root_trace_id"] = combat_trace.root_id
		event["trace_cause"] = combat_trace.cause


static func detail_allowed(
		event: Dictionary,
		record_detail_globally: bool,
		watch_unit_id: int
) -> bool:
	if record_detail_globally:
		return true
	if watch_unit_id == 0:
		return false
	var actor: Dictionary = event.get("actor", {})
	var target: Dictionary = event.get("target", {})
	var unit: Dictionary = event.get("unit", {})
	var actor_id := int(actor.get("id", 0))
	var target_id := int(target.get("id", 0))
	var unit_id := int(unit.get("id", 0))
	return actor_id == watch_unit_id or target_id == watch_unit_id or unit_id == watch_unit_id


static func raw_detail_matches_watch(fields: Dictionary, watch_unit_id: int) -> bool:
	for key in ["actor_unit", "target_unit", "unit"]:
		var raw: Variant = fields.get(key)
		if (
				raw is Object
				and is_instance_valid(raw)
				and (raw as Object).get_instance_id() == watch_unit_id
		):
			return true
	for key in ["actor", "target", "unit"]:
		var info: Variant = fields.get(key)
		if info is Dictionary and int((info as Dictionary).get("id", 0)) == watch_unit_id:
			return true
	return false


static func matches_filter(event: Dictionary, filter: Dictionary) -> bool:
	if filter.is_empty():
		return true
	if not _matches_metadata(event, filter):
		return false
	if not _matches_units(event, filter):
		return false
	if filter.has("soul") and String(event.get("soul", "")) != String(filter["soul"]):
		return false
	if filter.has("text"):
		var needle := String(filter["text"]).to_lower()
		if not needle.is_empty() and not _event_text(event).to_lower().contains(needle):
			return false
	return true


static func _matches_metadata(event: Dictionary, filter: Dictionary) -> bool:
	for key in ["category", "type", "importance"]:
		if filter.has(key) and String(event.get(key, "")) != String(filter[key]):
			return false
	if filter.has("run_id") and int(event.get("run_id", 0)) != int(filter["run_id"]):
		return false
	if filter.has("since_seq") and int(event.get("seq", 0)) < int(filter["since_seq"]):
		return false
	return true


static func _matches_units(event: Dictionary, filter: Dictionary) -> bool:
	if filter.has("actor_id"):
		var actor: Dictionary = event.get("actor", {})
		if int(actor.get("id", 0)) != int(filter["actor_id"]):
			return false
	if filter.has("target_id"):
		var target: Dictionary = event.get("target", {})
		if int(target.get("id", 0)) != int(filter["target_id"]):
			return false
	return true


static func export_jsonl(
		events: Array[Dictionary],
		meta: Dictionary,
		path: String = ""
) -> String:
	var target_path := path
	if target_path.is_empty():
		target_path = "user://debug/combat_%s.jsonl" % Time.get_datetime_string_from_system().replace(":", "-")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://debug"))
	var file := FileAccess.open(target_path, FileAccess.WRITE)
	if file == null:
		push_warning("CombatTelemetry：无法写入 %s" % target_path)
		return ""
	file.store_line(JSON.stringify(meta))
	for event in events:
		file.store_line(JSON.stringify(event))
	file.close()
	return ProjectSettings.globalize_path(target_path)


static func _event_text(event: Dictionary) -> String:
	var parts: Array[String] = [
		String(event.get("category", "")),
		String(event.get("type", "")),
		String(event.get("soul", "")),
		String(event.get("ability", "")),
		String(event.get("effect", "")),
		String(event.get("detail", "")),
	]
	var actor: Dictionary = event.get("actor", {})
	var target: Dictionary = event.get("target", {})
	parts.append(String(actor.get("name", "")))
	parts.append(String(target.get("name", "")))
	return " ".join(parts)
