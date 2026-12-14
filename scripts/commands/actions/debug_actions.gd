extends RefCounted

const DebugScript: GDScript = preload("res://scripts/test_api/debug.gd")


static func state(_args: PackedStringArray) -> Dictionary:
	return CommandResult.ok(DebugScript.get_debug_snapshot())
