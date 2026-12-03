class_name CombatAttr
extends RefCounted

var base_value: float = 0.0
var current_value: float = 0.0


func _init(initial_value: float = 0.0) -> void:
	base_value = initial_value
	current_value = initial_value
