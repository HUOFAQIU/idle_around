@abstract
class_name WindowHost
extends Control

signal passthrough_polygons_changed


@abstract
func ensure_panel(panel_id: StringName) -> BaseWindow


@abstract
func get_passthrough_rects() -> Array[Rect2]


@abstract
func get_passthrough_polygons() -> Array[PackedVector2Array]


@abstract
func get_passthrough_polygons_revision() -> int


@abstract
func should_lock_passthrough() -> bool


func _notify_passthrough_polygons_changed() -> void:
	passthrough_polygons_changed.emit()
