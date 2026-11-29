@tool
extends EditorPlugin

const STUDIO_VIEW_SCRIPT: GDScript = preload("res://engine_tools/vessel_studio/vessel_studio_view.gd")

var _studio: Control


func _enter_tree() -> void:
	_studio = STUDIO_VIEW_SCRIPT.new()
	_studio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_studio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio.size_flags_vertical = Control.SIZE_EXPAND_FILL
	EditorInterface.get_editor_main_screen().add_child(_studio)
	_make_visible(false)


func _exit_tree() -> void:
	if _studio == null:
		return
	_studio.queue_free()
	_studio = null


func _has_main_screen() -> bool:
	return true


func _make_visible(visible: bool) -> void:
	if _studio != null:
		_studio.visible = visible
		if visible and _studio.has_method("on_tab_shown"):
			_studio.call("on_tab_shown")


func _get_plugin_name() -> String:
	return "魂器工作台"


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("GridContainer", "EditorIcons")
