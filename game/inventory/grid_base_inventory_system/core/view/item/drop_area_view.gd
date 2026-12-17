@tool
class_name DropAreaView
extends Control


func _ready() -> void:
	if not Engine.is_editor_hint():
		GBIS.drag_controller.drag_started.connect(_show_area)
		GBIS.drag_controller.drag_ended.connect(hide)
	mouse_filter = Control.MOUSE_FILTER_STOP
	call_deferred("resize")
	hide()


func _show_area(_source: ContainerData, _item: ItemData) -> void:
	show()


func resize() -> void:
	if is_inside_tree():
		size = get_tree().root.size
		get_parent().move_child(self, 0)


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed(GBIS.input_click):
		GBIS.drag_controller.drop_to_world()
