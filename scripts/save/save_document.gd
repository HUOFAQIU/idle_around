class_name SaveDocument extends RefCounted

const VERSION: int = 3

const KEY_VERSION: String = "version"
const KEY_SAVED_AT: String = "saved_at_unix"
const KEY_PLAY_TIME: String = "play_time_sec"
const KEY_PLAYER: String = "player"
const KEY_MODS: String = "mods"
const KEY_CONTAINERS: String = "containers"
const KEY_DETACHED: String = "detached"
const KEY_COLLECTION: String = "collection"
const KEY_MAP_BOARD: String = "map_board"
const KEY_ORPHANED: String = "orphaned"

const DEFAULT_CHARACTER_ID: StringName = &"little_nun"
const DEFAULT_CHARACTER_NAME: String = "小修女"


static func empty() -> Dictionary:
	return {
		KEY_VERSION: VERSION,
		KEY_SAVED_AT: int(Time.get_unix_time_from_system()),
		KEY_PLAY_TIME: 0.0,
		KEY_PLAYER: {},
		KEY_MODS: [],
	}


static func build(
		play_time_sec: float,
		player_data: Dictionary = {},
		mods_snapshot: Array[Dictionary] = [],
) -> Dictionary:
	var document := empty()
	document[KEY_PLAY_TIME] = play_time_sec
	document[KEY_PLAYER] = player_data.duplicate(true)
	var resolved_mods := mods_snapshot if not mods_snapshot.is_empty() else capture_mods_snapshot()
	document[KEY_MODS] = resolved_mods
	return document


static func version_of(document: Dictionary) -> int:
	return int(document.get(KEY_VERSION, 0))


static func player_of(document: Dictionary) -> Dictionary:
	var raw: Variant = document.get(KEY_PLAYER, {})
	if raw is Dictionary:
		var player := raw as Dictionary
		if not player.is_empty():
			return player.duplicate(true)
	return {
		"character_id": DEFAULT_CHARACTER_ID,
		"display_name": DEFAULT_CHARACTER_NAME,
	}


static func capture_mods_snapshot() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	if ModLoader == null:
		return snapshot
	for mod in ModLoader.get_mods():
		if mod == null or not mod.loaded or mod.blocked:
			continue
		snapshot.append({
			"id": String(mod.id),
			"version": mod.version,
		})
	return snapshot


static func missing_mods_of(document: Dictionary) -> Array[String]:
	var missing: Array[String] = []
	var raw: Variant = document.get(KEY_MODS, [])
	if not raw is Array or ModLoader == null:
		return missing
	var loaded_ids := _loaded_mod_ids()
	for entry in raw as Array:
		if not entry is Dictionary:
			continue
		var mod_id := String((entry as Dictionary).get("id", ""))
		if not mod_id.is_empty() and not loaded_ids.has(mod_id) and not missing.has(mod_id):
			missing.append(mod_id)
	return missing


static func _loaded_mod_ids() -> Dictionary[String, bool]:
	var loaded_ids: Dictionary[String, bool] = {}
	for mod in ModLoader.get_mods():
		if mod != null and mod.loaded and not mod.blocked:
			loaded_ids[String(mod.id)] = true
	return loaded_ids
