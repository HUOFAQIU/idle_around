extends Control


func _ready() -> void:
	var panel := get_node_or_null("Panel") as Panel
	if panel == null:
		return
	var style := panel.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	style.bg_color = Color("#52b3faeb")
	style.border_color = Color("#d1f0ff")
	panel.add_theme_stylebox_override("panel", style)
