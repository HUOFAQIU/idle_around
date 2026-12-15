class_name ModInfo
extends RefCounted

enum Source {
	LOCAL,
	WORKSHOP,
	BUILTIN,
}

enum LoadState {
	PENDING,
	DISABLED,
	BLOCKED,
	MOUNT_FAILED,
	LOADED_LOOSE,
	LOADED_PACK,
}

const ContentKindScript: GDScript = preload("res://scripts/content/content_kind.gd")

var id: StringName = &""
var name: String = ""
var version: String = "0.0.0"
var author: String = ""
var description: String = ""
var source: Source = Source.LOCAL
var root_path: String = ""
var manifest_path: String = ""
var pack_path: String = ""
var manifest: ModManifest
var configured_enabled: bool = true
var load_state: LoadState = LoadState.PENDING
var counts: Dictionary[int, int] = {}
var errors: Array[String] = []
var warnings: Array[String] = []


static func is_loaded_state(state: int) -> bool:
	return state == LoadState.LOADED_LOOSE or state == LoadState.LOADED_PACK


func is_builtin() -> bool:
	return source == Source.BUILTIN


func is_loaded() -> bool:
	return is_loaded_state(load_state)


func is_mounted() -> bool:
	return load_state == LoadState.LOADED_PACK


func is_blocked() -> bool:
	return load_state == LoadState.BLOCKED


func is_disabled() -> bool:
	return load_state == LoadState.DISABLED


func is_mount_failed() -> bool:
	return load_state == LoadState.MOUNT_FAILED


func has_pending_enabled_change() -> bool:
	return configured_enabled != (load_state != LoadState.DISABLED)


func increment_count(kind: int) -> void:
	counts[kind] = int(counts.get(kind, 0)) + 1


func get_count(kind: int) -> int:
	return int(counts.get(kind, 0))
