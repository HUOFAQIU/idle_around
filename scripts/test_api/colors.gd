extends RefCounted


static func get_game_color(constant_name: String) -> String:
	var palette := GameColorCatalog.colors()
	if not palette.has(constant_name):
		return ""
	var color := palette[constant_name]
	return "#" + color.to_html(color.a < 1.0)


static func get_color_catalog() -> Dictionary:
	return {
		"groups": GameColorCatalog.groups(),
		"aliases": GameColorCatalog.aliases(),
		"ungrouped": GameColorCatalog.ungrouped(),
		"status": GameColorCatalog.status_entries(),
		"terminal": GameColorCatalog.terminal_palette(),
	}


static func validate_color_groups() -> Array[String]:
	return GameColorCatalog.validate()
