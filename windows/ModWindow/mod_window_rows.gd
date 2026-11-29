class_name ModWindowRows extends RefCounted


static func add_mod_row(
	parent: VBoxContainer,
	mod: Dictionary,
	has_pending: bool,
	on_toggled: Callable
) -> void:
	var mod_id := StringName(mod.get("id", ""))
	var builtin := bool(mod.get("builtin", false))
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	parent.add_child(row)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	row.add_child(top)

	var check := CheckBox.new()
	check.button_pressed = bool(mod.get("enabled", true))
	check.disabled = builtin
	check.tooltip_text = "内置 mod 不能禁用" if builtin else "启用/禁用；保存到 user://mods.cfg，重启游戏后生效"
	check.toggled.connect(on_toggled.bind(mod_id))
	top.add_child(check)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	top.add_child(info)

	var display_name := String(mod.get("name", ""))
	var name_label := Label.new()
	name_label.text = display_name if not display_name.is_empty() else String(mod_id)
	name_label.add_theme_font_size_override("font_size", 15)
	info.add_child(name_label)

	var meta_parts: Array[String] = [String(mod_id)]
	if builtin:
		meta_parts.append("内置")
	var version := String(mod.get("version", ""))
	if not version.is_empty():
		meta_parts.append("v" + version)
	var author := String(mod.get("author", ""))
	if not author.is_empty():
		meta_parts.append(author)
	var meta := Label.new()
	meta.text = " · ".join(meta_parts)
	meta.add_theme_font_size_override("font_size", 12)
	meta.add_theme_color_override("font_color", GameColors.to_color(GameColors.TEXT_SECONDARY))
	info.add_child(meta)

	var description := String(mod.get("description", ""))
	if not description.is_empty():
		var desc := Label.new()
		desc.text = description
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", GameColors.to_color(GameColors.DEBUG_HINT))
		info.add_child(desc)

	var status := Label.new()
	status.text = status_text(mod, has_pending)
	status.add_theme_color_override("font_color", status_color(mod, has_pending))
	top.add_child(status)

	var content := Label.new()
	content.text = "魂灵 %d · 怪物 %d · 魂器 %d · Cue %d" % [
		int(mod.get("souls", 0)),
		int(mod.get("monsters", 0)),
		int(mod.get("vessels", 0)),
		int(mod.get("cues", 0)),
	]
	var load_index := int(mod.get("load_index", -1))
	if load_index >= 0:
		content.text += " · 顺序 %d" % (load_index + 1)
	content.add_theme_font_size_override("font_size", 12)
	content.add_theme_color_override("font_color", GameColors.to_color(GameColors.TEXT_SECONDARY))
	top.add_child(content)

	_append_diag_labels(row, mod.get("errors", []), "! ", GameColors.to_color(GameColors.DAMAGE))
	_append_diag_labels(row, mod.get("warnings", []), "? ", GameColors.to_color(GameColors.WARNING))
	parent.add_child(HSeparator.new())


static func add_global_messages(
	parent: VBoxContainer,
	mods: Array[Dictionary],
	mod_field: String,
	all_messages: Array[String],
	heading_text: String,
	prefix: String,
	color: Color
) -> void:
	var known: Dictionary[String, bool] = {}
	for mod in mods:
		for message in mod.get(mod_field, []):
			known[String(message)] = true
	var leftovers: Array[String] = []
	for message in all_messages:
		if not known.has(message):
			leftovers.append(message)
	if leftovers.is_empty():
		return

	var heading := Label.new()
	heading.text = heading_text
	heading.add_theme_font_size_override("font_size", 14)
	heading.add_theme_color_override("font_color", color)
	parent.add_child(heading)
	_append_diag_labels(parent, leftovers, prefix, color)


static func add_order_row(
	parent: VBoxContainer,
	index: int,
	mod: ModInfo,
	count: int,
	previous_builtin: bool,
	on_move: Callable
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var index_label := Label.new()
	index_label.text = "%d." % (index + 1)
	index_label.custom_minimum_size = Vector2(32, 0)
	index_label.add_theme_color_override("font_color", GameColors.to_color(GameColors.TEXT_SECONDARY))
	row.add_child(index_label)

	var name_label := Label.new()
	name_label.text = "%s  (%s)" % [
		mod.name if not mod.name.is_empty() else String(mod.id),
		String(mod.id),
	]
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)

	var state := Label.new()
	state.text = order_state_text(mod)
	state.add_theme_color_override("font_color", order_state_color(mod))
	row.add_child(state)

	var builtin := mod.is_builtin()
	var up := Button.new()
	up.text = "↑"
	up.tooltip_text = "内置 mod 固定在最前" if builtin else "上移"
	up.disabled = builtin or index == 0 or previous_builtin
	up.pressed.connect(on_move.bind(index, -1))
	row.add_child(up)

	var down := Button.new()
	down.text = "↓"
	down.tooltip_text = "内置 mod 固定在最前" if builtin else "下移"
	down.disabled = builtin or index >= count - 1
	down.pressed.connect(on_move.bind(index, 1))
	row.add_child(down)

	parent.add_child(HSeparator.new())


static func order_state_text(mod: ModInfo) -> String:
	if mod.blocked:
		return "被阻止"
	if mod.is_builtin():
		return "内置" if not mod.loaded else "内置 · 已加载"
	if not mod.enabled:
		return "已禁用"
	return "已加载" if mod.loaded else "未加载"


static func order_state_color(mod: ModInfo) -> Color:
	if mod.blocked:
		return GameColors.to_color(GameColors.DAMAGE)
	if not mod.enabled:
		return GameColors.to_color(GameColors.TEXT_DISABLED)
	if mod.loaded:
		return GameColors.to_color(GameColors.SUCCESS)
	return GameColors.to_color(GameColors.WARNING)


static func status_text(mod: Dictionary, has_pending: bool) -> String:
	var parts: Array[String] = []
	if bool(mod.get("blocked", false)):
		parts.append("被阻止")
	elif not bool(mod.get("enabled", true)):
		parts.append("已禁用")
	elif bool(mod.get("loaded", false)):
		parts.append("已加载")
		if bool(mod.get("builtin", false)):
			parts.append("内置")
		else:
			parts.append("PCK" if bool(mod.get("mounted", false)) else "目录")
	else:
		parts.append("未加载")
	if has_pending:
		parts.append("重启后生效")
	return " · ".join(parts)


static func status_color(mod: Dictionary, has_pending: bool) -> Color:
	var mod_errors: Array = mod.get("errors", [])
	if bool(mod.get("blocked", false)) or not mod_errors.is_empty():
		return GameColors.to_color(GameColors.DAMAGE)
	var mod_warnings: Array = mod.get("warnings", [])
	if not mod_warnings.is_empty():
		return GameColors.to_color(GameColors.WARNING)
	if has_pending:
		return GameColors.to_color(GameColors.WARNING)
	if not bool(mod.get("enabled", true)):
		return GameColors.to_color(GameColors.TEXT_DISABLED)
	if bool(mod.get("loaded", false)):
		return GameColors.to_color(GameColors.SUCCESS)
	return GameColors.to_color(GameColors.WARNING)


static func _append_diag_labels(
	parent: VBoxContainer,
	messages: Array,
	prefix: String,
	color: Color
) -> void:
	for message in messages:
		var label := Label.new()
		label.text = prefix + String(message)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", color)
		parent.add_child(label)
