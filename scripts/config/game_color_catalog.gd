class_name GameColorCatalog
extends RefCounted

const GROUPS := {
	"战斗状态": [
		"DAMAGE", "CRIT", "BURN", "POISON", "HASTE", "SLOW",
		"CHARGE", "HEAL", "REGEN", "FREEZE", "SHIELD",
	],
	"UI 文字": [
		"TEXT_PRIMARY", "TEXT_SECONDARY", "TEXT_DISABLED", "TEXT_OUTLINE", "TEXT_OUTLINE_SOFT",
	],
	"面板 / 提示": ["TOOLTIP_BG", "TOOLTIP_BORDER", "PANEL_SEPARATOR", "WINDOW_TITLE_BAR"],
	"语义色": ["FACE_ACCENT", "ACCENT", "ACCENT_TEXT", "SUCCESS", "WARNING", "DANGER", "INFO"],
	"背包网格": [
		"GRID_BORDER", "GRID_EMPTY", "GRID_TAKEN", "GRID_CONFLICT", "GRID_AVAILABLE",
		"SOUL_NAME_OUTLINE", "STACK_NUM",
	],
	"调试面板": ["DEBUG_TEXT", "DEBUG_HINT"],
}


static func colors() -> Dictionary[String, Color]:
	var result: Dictionary[String, Color] = {}
	for script: GDScript in [GameColors, GameTheme]:
		var constants := script.get_script_constant_map()
		for name in constants:
			if constants[name] is Color:
				result[String(name)] = constants[name]
	return result


static func groups() -> Array[Dictionary]:
	var palette := colors()
	var result: Array[Dictionary] = []
	for title in GROUPS:
		var entries: Array[Dictionary] = []
		for name in GROUPS[title]:
			if palette.has(name):
				entries.append(_entry(name, palette[name]))
		result.append({"title": title, "colors": entries})
	return result


static func aliases() -> Array[Dictionary]:
	var palette := colors()
	var by_color: Dictionary = {}
	for name in palette:
		var color := palette[name]
		if not by_color.has(color):
			by_color[color] = []
		by_color[color].append(name)
	var result: Array[Dictionary] = []
	for color: Color in by_color:
		var names: Array = by_color[color]
		if names.size() > 1:
			result.append({"hex": _hex(color), "color": color, "names": names})
	return result


static func ungrouped() -> Array[Dictionary]:
	var palette := colors()
	for names in GROUPS.values():
		for name in names:
			palette.erase(name)
	var result: Array[Dictionary] = []
	for name in palette:
		result.append(_entry(name, palette[name]))
	return result


static func status_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for label in GameColors.STATUS:
		result.append(_entry(label, GameColors.status_color(label)))
	return result


static func terminal_palette() -> Dictionary:
	var entries: Array[Dictionary] = []
	for index in TerminalPalette.COLORS.size():
		entries.append(_entry("ANSI %d" % index, TerminalPalette.color(index)))
	var defaults: Array[Dictionary] = [
		_entry("默认前景", TerminalPalette.DEFAULT_FG_COLOR),
		_entry("默认背景", TerminalPalette.DEFAULT_BG_COLOR),
	]
	return {"colors": entries, "defaults": defaults}


static func stats() -> Dictionary:
	var palette := colors()
	var unique: Dictionary = {}
	for color in palette.values():
		unique[color] = true
	return {"constants": palette.size(), "unique": unique.size()}


static func validate() -> Array[String]:
	var palette := colors()
	var problems: Array[String] = []
	_validate_groups(palette, problems)
	var rx := RegEx.new()
	if rx.compile(GameColors.STATUS_PATTERN) != OK:
		problems.append("STATUS_PATTERN 无法编译")
		return problems
	for label in GameColors.STATUS:
		var found := rx.search(label)
		if found == null or found.get_string() != label:
			problems.append("STATUS_PATTERN 未完整匹配状态词「%s」（长词须排在短词前）" % label)
	return problems


static func _validate_groups(palette: Dictionary, problems: Array[String]) -> void:
	var seen: Dictionary = {}
	for title in GROUPS:
		for name in GROUPS[title]:
			if not palette.has(name):
				problems.append("分组「%s」引用了不存在的颜色 %s" % [title, name])
			elif seen.has(name):
				problems.append("颜色常量 %s 被重复归类：%s、%s" % [name, seen[name], title])
			seen[name] = title
	for name in palette:
		if not seen.has(name):
			problems.append("颜色常量 %s 未归类" % name)


static func _hex(color: Color) -> String:
	return "#" + color.to_html(color.a < 1.0)


static func _entry(name: String, color: Color) -> Dictionary:
	return {"name": name, "hex": _hex(color), "color": color}
