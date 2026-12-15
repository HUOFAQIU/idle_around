extends RefCounted

const TerminalTuiScript = preload("res://scripts/terminal/terminal_tui.gd")
const MAX_TABLE_COLUMNS: int = 8


static func format(value: Variant) -> PackedStringArray:
	if value == null:
		return PackedStringArray()
	if value is String:
		return String(value).split("\n")
	if value is bool or value is int or value is float:
		return PackedStringArray([str(value)])
	return JSON.stringify(_json_safe(value), "\t").split("\n")


static func format_ansi(value: Variant, use_nerd: bool = false) -> PackedStringArray:
	if value == null:
		return PackedStringArray()
	if value is String:
		return String(value).split("\n")
	if value is bool or value is int or value is float:
		return PackedStringArray([str(value)])
	if value is Array and _is_tabular_rows(value as Array):
		return TerminalTuiScript.table(value as Array)
	return TerminalTuiScript.tree(value, "", use_nerd)


static func _is_tabular_rows(rows: Array) -> bool:
	if rows.is_empty():
		return false
	var cols: Dictionary = {}
	for row in rows:
		if not row is Dictionary:
			return false
		var dict := row as Dictionary
		if dict.is_empty():
			return false
		for key in dict:
			cols[String(key)] = true
			var v: Variant = dict[key]
			if v is Dictionary:
				return false
			if v is Array and (v as Array).size() > 3:
				return false
	return cols.size() <= MAX_TABLE_COLUMNS


static func _json_safe(value: Variant) -> Variant:
	if value is Dictionary:
		var result := {}
		for key in value:
			result[String(key)] = _json_safe(value[key])
		return result
	if value is Array:
		var result := []
		for item in value:
			result.append(_json_safe(item))
		return result
	return _json_scalar(value)


static func _json_scalar(value: Variant) -> Variant:
	if value is StringName:
		return String(value)
	if value is Vector2:
		return [value.x, value.y]
	if value is Vector2i:
		return [value.x, value.y]
	if value is Rect2:
		return [value.position.x, value.position.y, value.size.x, value.size.y]
	if value is Rect2i:
		return [value.position.x, value.position.y, value.size.x, value.size.y]
	if value is Color:
		return value.to_html()
	return value
