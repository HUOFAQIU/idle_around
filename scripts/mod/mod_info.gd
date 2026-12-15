class_name ModInfo
extends RefCounted

enum Source {
	LOCAL,
	WORKSHOP,
	BUILTIN,
}

const ContentKindScript: GDScript = preload("res://scripts/mod/content_kind.gd")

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
var enabled: bool = true
var blocked: bool = false
var loaded: bool = false
var mounted: bool = false
var counts: Dictionary[int, int] = {}
var errors: Array[String] = []
var warnings: Array[String] = []


func is_builtin() -> bool:
	return source == Source.BUILTIN


func increment_count(kind: int) -> void:
	counts[kind] = int(counts.get(kind, 0)) + 1


func get_count(kind: int) -> int:
	return int(counts.get(kind, 0))
