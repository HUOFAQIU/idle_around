class_name MonsterSoulEditor
extends VBoxContainer

signal dirty_changed
signal visuals_refresh_requested
signal open_soul_requested(soul_id: String)

var _data: WorkbenchMonsterData
var _monster: MonsterData
var _soul_section: WorkbenchSection
var _soul_add_opt: OptionButton
var _soul_list_box: VBoxContainer


func setup(data: WorkbenchMonsterData) -> void:
	_data = data
	add_theme_constant_override("separation", 6)
	add_child(HSeparator.new())
	_soul_section = WorkbenchSection.new("魂灵配置 (soul_entries)", false, "0 项")
	add_child(_soul_section)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 6)
	_soul_section.content.add_child(add_row)

	_soul_add_opt = OptionButton.new()
	_soul_add_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_soul_add_opt.pressed.connect(refresh_soul_dropdown)
	add_row.add_child(_soul_add_opt)

	var add_btn := Button.new()
	add_btn.text = "+ 添加"
	add_btn.pressed.connect(_on_add_soul_pressed)
	add_row.add_child(add_btn)

	_soul_list_box = VBoxContainer.new()
	_soul_list_box.add_theme_constant_override("separation", 6)
	_soul_section.content.add_child(_soul_list_box)


func populate_dropdown() -> void:
	if _data == null or _soul_add_opt == null:
		return
	_soul_add_opt.clear()
	for s in _data.souls:
		_soul_add_opt.add_item(String(s.get("label", "Soul")))


func refresh_soul_dropdown() -> void:
	if _data == null or _soul_add_opt == null:
		return
	var prev_id := ""
	if _soul_add_opt.selected >= 0 and _soul_add_opt.selected < _data.souls.size():
		prev_id = String(_data.souls[_soul_add_opt.selected].get("id", ""))
	_data.reload_souls()
	_soul_add_opt.clear()
	var restore_idx: int = 0
	for i in range(_data.souls.size()):
		var entry := _data.souls[i]
		_soul_add_opt.add_item(String(entry.get("label", "Soul")))
		if not prev_id.is_empty() and String(entry.get("id", "")) == prev_id:
			restore_idx = i
	if _soul_add_opt.item_count > 0:
		_soul_add_opt.select(restore_idx)


func set_monster(m: MonsterData) -> void:
	_monster = m
	rebuild_list()


func rebuild_list() -> void:
	for child in _soul_list_box.get_children():
		child.queue_free()
	if _monster == null:
		if _soul_section != null:
			_soul_section.set_badge("—", WorkbenchTheme.MUTED_COLOR)
		return
	_update_section_badge()
	if _monster.soul_entries.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "（尚未配置魂灵，请在上方选择并添加）"
		empty_lbl.add_theme_color_override("font_color", MonsterStatsEditor.SUB_COLOR)
		_soul_list_box.add_child(empty_lbl)
		return
	for i in range(_monster.soul_entries.size()):
		var entry := _monster.soul_entries[i]
		if entry != null:
			_add_soul_card(i, entry)


func _update_section_badge() -> void:
	if _soul_section == null:
		return
	var cnt := _monster.soul_entries.size()
	_soul_section.set_badge(
			"%d 项" % cnt if cnt > 0 else "空",
			WorkbenchTheme.ACTIVE_TAB_COLOR if cnt > 0 else WorkbenchTheme.MUTED_COLOR
	)


func _add_soul_card(idx: int, entry: MonsterSoulEntry) -> void:
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.16, 0.21, 0.85)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(6)
	card.add_theme_stylebox_override("panel", sb)
	_soul_list_box.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	box.add_child(top)

	var soul_res := _data.find_soul(entry.soul_id)
	_add_soul_header(top, idx, entry, soul_res)
	_add_soul_drop_controls(box, entry, soul_res)


func _add_soul_header(
		top: HBoxContainer,
		i: int,
		entry: MonsterSoulEntry,
		soul_res: SoulData
) -> void:
	var s_name: String = (
			soul_res.item_name
			if (soul_res != null and not soul_res.item_name.is_empty())
			else String(entry.soul_id)
	)
	if s_name.is_empty():
		s_name = "未命名魂灵"
	var name_lbl := Label.new()
	name_lbl.text = "%d. %s" % [i + 1, s_name]
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_lbl)

	var sid := String(entry.soul_id)
	var jump_soul_btn := Button.new()
	jump_soul_btn.text = "↗"
	jump_soul_btn.focus_mode = Control.FOCUS_NONE
	jump_soul_btn.tooltip_text = "跳到「魂灵 Soul」查看 %s" % s_name
	jump_soul_btn.pressed.connect(func() -> void:
		if not sid.is_empty():
			open_soul_requested.emit(sid)
	)
	top.add_child(jump_soul_btn)

	var up_btn := Button.new()
	up_btn.text = "↑"
	up_btn.disabled = (i == 0)
	up_btn.pressed.connect(func() -> void: _move_soul_entry(i, -1))
	top.add_child(up_btn)

	var dn_btn := Button.new()
	dn_btn.text = "↓"
	dn_btn.disabled = (i == _monster.soul_entries.size() - 1)
	dn_btn.pressed.connect(func() -> void: _move_soul_entry(i, 1))
	top.add_child(dn_btn)

	var del_btn := Button.new()
	del_btn.text = "×"
	del_btn.pressed.connect(func() -> void: _remove_soul_entry(i))
	top.add_child(del_btn)


func _add_soul_drop_controls(
		box: VBoxContainer,
		entry: MonsterSoulEntry,
		soul_res: SoulData
) -> void:
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 6)
	box.add_child(bot)

	var sum_lbl := Label.new()
	sum_lbl.text = _data.format_soul_summary(soul_res)
	sum_lbl.add_theme_font_size_override("font_size", 12)
	sum_lbl.add_theme_color_override("font_color", MonsterStatsEditor.SUB_COLOR)
	sum_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot.add_child(sum_lbl)

	var drop_lbl := Label.new()
	drop_lbl.text = "掉率"
	drop_lbl.add_theme_font_size_override("font_size", 12)
	bot.add_child(drop_lbl)

	var drop_spin := SpinBox.new()
	drop_spin.min_value = 0.0
	drop_spin.max_value = 1.0
	drop_spin.step = 0.05
	drop_spin.value = entry.drop_chance
	drop_spin.custom_minimum_size = Vector2(74, 0)
	drop_spin.value_changed.connect(func(v: float) -> void:
		entry.drop_chance = v
		dirty_changed.emit()
	)
	bot.add_child(drop_spin)


func _on_add_soul_pressed() -> void:
	var s_idx := _soul_add_opt.selected
	if _monster == null or s_idx < 0 or s_idx >= _data.souls.size():
		return
	var soul := _data.souls[s_idx].get("resource") as SoulData
	if soul == null:
		return
	var entry := MonsterSoulEntry.new()
	entry.soul_id = StringName(String(_data.souls[s_idx].get("id", "")))
	entry.drop_chance = 0.2
	_monster.soul_entries.append(entry)
	rebuild_list()
	visuals_refresh_requested.emit()
	dirty_changed.emit()


func _move_soul_entry(idx: int, delta: int) -> void:
	if _monster == null:
		return
	var target := idx + delta
	if target < 0 or target >= _monster.soul_entries.size():
		return
	var tmp := _monster.soul_entries[idx]
	_monster.soul_entries[idx] = _monster.soul_entries[target]
	_monster.soul_entries[target] = tmp
	rebuild_list()
	dirty_changed.emit()


func _remove_soul_entry(idx: int) -> void:
	if _monster == null or idx < 0 or idx >= _monster.soul_entries.size():
		return
	_monster.soul_entries.remove_at(idx)
	rebuild_list()
	visuals_refresh_requested.emit()
	dirty_changed.emit()
