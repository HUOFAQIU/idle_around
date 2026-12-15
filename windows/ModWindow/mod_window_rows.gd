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

	_add_mod_details(info, mod, mod_id, builtin)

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
	content.add_theme_color_override("font_color", GameTheme.TEXT_SECONDARY)
	top.add_child(content)

	_append_diag_labels(row, mod.get("errors", []), "! ", GameTheme.DANGER)
	_append_diag_labels(row, mod.get("warnings", []), "? ", GameTheme.WARNING)
	parent.add_child(HSeparator.new())


static func _add_mod_details(
		info: VBoxContainer,
		mod: Dictionary,
		mod_id: StringName,
		builtin: bool
) -> void:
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
	meta.add_theme_color_override("font_color", GameTheme.TEXT_SECONDARY)
	info.add_child(meta)

	var description := String(mod.get("description", ""))
	if not description.is_empty():
		var desc := Label.new()
		desc.text = description
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", GameTheme.DEBUG_HINT)
		info.add_child(desc)


static func add_global_messages(
		parent: VBoxContainer,
		mods: Array[Dictionary],
		mod_field: String,
		all_messages: Array[String]
) -> void:
	var warning := mod_field == "warnings"
	var heading_text := "加载器警告" if warning else "加载器错误"
	var prefix := "? " if warning else "! "
	var color := GameTheme.WARNING if warning else GameTheme.DANGER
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
		order: Array[StringName],
		on_move: Callable
) -> void:
	var mod := ModLoader.get_mod(order[index])
	if mod == null:
		return
	var previous_builtin := index > 0 and ModLoader.get_mod(order[index - 1]).is_builtin()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var index_label := Label.new()
	index_label.text = "%d." % (index + 1)
	index_label.custom_minimum_size = Vector2(32, 0)
	index_label.add_theme_color_override("font_color", GameTheme.TEXT_SECONDARY)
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
	down.disabled = builtin or index >= order.size() - 1
	down.pressed.connect(on_move.bind(index, 1))
	row.add_child(down)

	parent.add_child(HSeparator.new())


static func order_state_text(mod: ModInfo) -> String:
	match mod.load_state:
		ModInfo.LoadState.BLOCKED:
			return "被阻止"
		ModInfo.LoadState.MOUNT_FAILED:
			return "挂载失败"
		ModInfo.LoadState.DISABLED:
			return "已禁用"
		ModInfo.LoadState.LOADED_LOOSE, ModInfo.LoadState.LOADED_PACK:
			return "内置 · 已加载" if mod.is_builtin() else "已加载"
		_:
			return "内置" if mod.is_builtin() else "未加载"


static func order_state_color(mod: ModInfo) -> Color:
	match mod.load_state:
		ModInfo.LoadState.BLOCKED, ModInfo.LoadState.MOUNT_FAILED:
			return GameTheme.DANGER
		ModInfo.LoadState.DISABLED:
			return GameTheme.TEXT_DISABLED
		ModInfo.LoadState.LOADED_LOOSE, ModInfo.LoadState.LOADED_PACK:
			return GameTheme.SUCCESS
		_:
			return GameTheme.WARNING


static func _load_state_parts(mod: Dictionary, load_state: int) -> Array[String]:
	match load_state:
		ModInfo.LoadState.BLOCKED:
			return ["被阻止"]
		ModInfo.LoadState.MOUNT_FAILED:
			return ["挂载失败"]
		ModInfo.LoadState.DISABLED:
			return ["已禁用"]
		ModInfo.LoadState.LOADED_LOOSE:
			return ["已加载", "内置" if bool(mod.get("builtin", false)) else "目录"]
		ModInfo.LoadState.LOADED_PACK:
			return ["已加载", "内置" if bool(mod.get("builtin", false)) else "PCK"]
		_:
			return ["未加载"]


static func status_text(mod: Dictionary, has_pending: bool) -> String:
	var load_state := int(mod.get("load_state", ModInfo.LoadState.PENDING))
	var parts := _load_state_parts(mod, load_state)
	if has_pending:
		parts.append("重启后生效")
	return " · ".join(parts)


static func status_color(mod: Dictionary, has_pending: bool) -> Color:
	var load_state := int(mod.get("load_state", ModInfo.LoadState.PENDING))
	var mod_errors: Array = mod.get("errors", [])
	var failed := (
			load_state == ModInfo.LoadState.BLOCKED
			or load_state == ModInfo.LoadState.MOUNT_FAILED
	)
	if failed or not mod_errors.is_empty():
		return GameTheme.DANGER
	var mod_warnings: Array = mod.get("warnings", [])
	if has_pending or not mod_warnings.is_empty():
		return GameTheme.WARNING
	if load_state == ModInfo.LoadState.DISABLED:
		return GameTheme.TEXT_DISABLED
	if ModInfo.is_loaded_state(load_state):
		return GameTheme.SUCCESS
	return GameTheme.WARNING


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
