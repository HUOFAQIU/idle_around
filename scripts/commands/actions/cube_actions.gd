extends RefCounted

const Cube: GDScript = preload("res://scripts/test_api/cube.gd")


static func state(_args: PackedStringArray) -> Dictionary:
	return CommandResult.ok(Cube.get_cube_state())
