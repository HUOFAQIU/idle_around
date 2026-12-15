class_name WorkbenchMonsterPanel
extends Control

signal status_changed(msg: String, is_warn: bool)
signal action_toast_requested(
		msg: String,
		kind: String,
		action_label: String,
		action_cb: Callable,
		duration: float
)
signal dirty_changed(is_dirty: bool)
signal trial_stop_requested
signal open_soul_requested(soul_id: String)
signal open_vessel_requested(vessel_id: String)
signal subject_changed(label: String)

var _data: WorkbenchMonsterData
var _stage: WorkbenchStage
var _characters: Array[CharacterDefinition] = []
var _subject_entries: Array[Dictionary] = []
var _current_idx: int = -1
var _dirty: bool = false
var _undo_stack := WorkbenchUndoStack.new()

var _left_panel: PanelContainer
var _right_panel: PanelContainer
var _subject_opt: OptionButton
var _save_btn: Button
var _audit_label: Label

var _stats_editor: MonsterStatsEditor
var _soul_editor: MonsterSoulEditor
var _visual_editor: MonsterVisualEditor
var _create_dialog := MonsterCreateDialog.new()


func setup(data: WorkbenchMonsterData, stage: WorkbenchStage) -> void:
	_data = data
	_stage = stage
	_characters = CharacterCatalog.all()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_left_panel()
	_build_right_panel()
	_create_dialog.build(self, _data)
	_create_dialog.created.connect(_on_monster_created)
	reload_subjects(0)


func reload_subjects(prefer_idx: int = -1) -> void:
	var keep_idx := _current_idx if prefer_idx < 0 else prefer_idx
	_subject_entries.clear()
	for i in range(_data.monsters.size()):
		var entry := _data.monsters[i]
		_subject_entries.append({
			"kind": "monster",
			"monster_idx": i,
			"entry": entry,
		})
	for ch in _characters:
		if ch != null and ch.profile != null:
			_subject_entries.append({
				"kind": "player",
				"char_def": ch,
			})
	_populate_dropdowns()
	if not _subject_entries.is_empty():
		select_subject(clampi(keep_idx, 0, _subject_entries.size() - 1))


func select_monster_by_index(monster_idx: int) -> void:
	for i in range(_subject_entries.size()):
		var s := _subject_entries[i]
		if String(s.get("kind", "")) == "monster" and int(s.get("monster_idx", -1)) == monster_idx:
			select_subject(i)
			return


func current_monster() -> MonsterData:
	if _current_idx < 0 or _current_idx >= _subject_entries.size():
		return null
	var s := _subject_entries[_current_idx]
	if String(s.get("kind", "")) != "monster":
		return null
	var entry: Dictionary = s.get("entry", {})
	return entry.get("resource") as MonsterData


func step_ui() -> void:
	if visible and _visual_editor != null:
		_visual_editor.step_ui()


func save_current() -> void:
	_on_save_pressed()


func set_side_panels_visible(on: bool) -> void:
	if _left_panel != null:
		_left_panel.visible = on
	if _right_panel != null:
		_right_panel.visible = on


func refresh_soul_dropdown() -> void:
	if _soul_editor != null:
		_soul_editor.refresh_soul_dropdown()


func select_subject(idx: int) -> void:
	if idx < 0 or idx >= _subject_entries.size():
		return
	trial_stop_requested.emit()
	_undo_stack.clear()
	_current_idx = idx
	_subject_opt.select(idx)
	subject_changed.emit(current_subject_label())
	var s := _subject_entries[idx]
	if String(s.get("kind", "")) == "player":
		var ch := s.get("char_def") as CharacterDefinition
		_stage.set_player_profile(ch.profile)
		_sync_ui_from_player(ch)
		_mark_dirty(false)
		status_changed.emit("已载入主角 %s" % ch.display_name, false)
	else:
		var entry: Dictionary = s.get("entry", {})
		var m := entry.get("resource") as MonsterData
		_stage.set_monster(m)
		_sync_ui_from_monster()
		_mark_dirty(false)
		status_changed.emit("已载入 %s" % String(entry.get("id", "")), false)


func get_palette_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(_subject_entries.size()):
		var sub: Dictionary = _subject_entries[i]
		var kind := String(sub.get("kind", "monster"))
		if kind == "player":
			var ch := sub.get("char_def") as CharacterDefinition
			if ch != null and ch.profile != null:
				var pname := String(ch.display_name)
				out.append({
					"subject_idx": i,
					"category": "主角",
					"title": pname,
					"hint": "主角标定",
					"keywords": "player character 主角 %s %s" % [pname, String(ch.id)],
				})
		else:
			var entry: Dictionary = sub.get("entry", {})
			var m := entry.get("resource") as MonsterData
			if m != null:
				var mname := m.display_name if not m.display_name.is_empty() else String(entry.get("id", ""))
				var mid := String(entry.get("id", ""))
				out.append({
					"subject_idx": i,
					"category": "怪物",
					"title": mname,
					"hint": mid,
					"keywords": "monster enemy 怪物 %s %s" % [mname, mid],
				})
	return out


func undo_last() -> void:
	var step := _undo_stack.pop_undo()
	if step.is_empty():
		status_changed.emit("没有可撤销的标定修改", true)
		return
	_apply_visual_snapshot(step["before"] as Dictionary)
	status_changed.emit("已撤销：%s" % String(step.get("label", "")), false)


func redo_last() -> void:
	var step := _undo_stack.pop_redo()
	if step.is_empty():
		status_changed.emit("没有可重做的标定修改", true)
		return
	_apply_visual_snapshot(step["after"] as Dictionary)
	status_changed.emit("已重做：%s" % String(step.get("label", "")), false)


func current_subject_label() -> String:
	var m := current_monster()
	if m != null:
		return m.display_name if not m.display_name.is_empty() else "当前怪物"
	var ch := _current_player_def()
	if ch != null:
		return "主角 · %s" % String(ch.display_name)
	return "未选中"


func cycle_monster_subject() -> String:
	var monster_indices: Array[int] = []
	for i in range(_subject_entries.size()):
		if String(_subject_entries[i].get("kind", "monster")) == "monster":
			monster_indices.append(i)
	if monster_indices.is_empty():
		return current_subject_label()
	var pos := monster_indices.find(_current_idx)
	var next_idx := monster_indices[(pos + 1) % monster_indices.size()]
	select_subject(next_idx)
	return current_subject_label()


func _current_subject() -> Dictionary:
	if _current_idx < 0 or _current_idx >= _subject_entries.size():
		return {}
	return _subject_entries[_current_idx]


func _current_player_def() -> CharacterDefinition:
	var s := _current_subject()
	if String(s.get("kind", "")) != "player":
		return null
	return s.get("char_def") as CharacterDefinition


func _make_panel_style() -> StyleBoxFlat:
	return WorkbenchTheme.make_panel_style(0.88, 6, 10, 8)


func _build_left_panel() -> void:
	_left_panel = PanelContainer.new()
	_left_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_left_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left_panel.offset_left = 10
	_left_panel.offset_right = 336
	_left_panel.offset_top = 98
	_left_panel.offset_bottom = -12
	add_child(_left_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)

	MonsterStatsEditor.add_section_title(vbox, "标定对象（怪物 / 伙伴 / 主角）")

	_subject_opt = OptionButton.new()
	_subject_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subject_opt.item_selected.connect(select_subject)
	vbox.add_child(_subject_opt)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	vbox.add_child(act_row)

	var new_btn := Button.new()
	new_btn.text = "+ 新建怪物"
	new_btn.pressed.connect(func() -> void:
		_create_dialog.open(get_viewport_rect().size)
	)
	act_row.add_child(new_btn)

	_save_btn = Button.new()
	_save_btn.text = "保存 .tres"
	_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_btn.pressed.connect(_on_save_pressed)
	act_row.add_child(_save_btn)

	_audit_label = Label.new()
	_audit_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_audit_label.text = "✓ 校验通过"
	act_row.add_child(_audit_label)

	_build_stats_and_soul_editors(vbox)


func _build_stats_and_soul_editors(vbox: VBoxContainer) -> void:
	_stats_editor = MonsterStatsEditor.new()
	vbox.add_child(_stats_editor)
	_stats_editor.build()
	_stats_editor.dirty_changed.connect(_mark_dirty)
	_stats_editor.visuals_refresh_requested.connect(_stage.refresh_visuals)
	_stats_editor.subject_label_refresh_requested.connect(func() -> void:
		_refresh_subject_dropdown_label(_current_idx)
	)
	_stats_editor.body_radius_changed.connect(_on_body_radius_changed)
	_stats_editor.attached_vessel_changed.connect(_stage.set_attached_vessel)
	_stats_editor.open_vessel_requested.connect(func(vid: String) -> void:
		open_vessel_requested.emit(vid)
	)
	_stats_editor.save_vessel_requested.connect(_on_save_attached_vessel)
	_stats_editor.status_changed.connect(func(msg: String, is_warn: bool) -> void:
		status_changed.emit(msg, is_warn)
	)

	_soul_editor = MonsterSoulEditor.new()
	vbox.add_child(_soul_editor)
	_soul_editor.setup(_data)
	_soul_editor.dirty_changed.connect(_mark_dirty)
	_soul_editor.visuals_refresh_requested.connect(_stage.refresh_visuals)
	_soul_editor.open_soul_requested.connect(func(sid: String) -> void:
		open_soul_requested.emit(sid)
	)


func _build_right_panel() -> void:
	_right_panel = PanelContainer.new()
	_right_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_right_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_right_panel.offset_left = -350
	_right_panel.offset_right = -10
	_right_panel.offset_top = 98
	_right_panel.offset_bottom = -12
	add_child(_right_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_panel.add_child(scroll)

	_visual_editor = MonsterVisualEditor.new()
	scroll.add_child(_visual_editor)
	_visual_editor.setup(_stage)
	_visual_editor.visual_scale_changed.connect(_on_visual_scale_changed)
	_visual_editor.hit_height_changed.connect(_on_hit_height_changed)
	_visual_editor.debris_color_changed.connect(_on_debris_color_changed)
	_visual_editor.reset_visual_requested.connect(_on_reset_visual_pressed)
	_visual_editor.dirty_changed.connect(_mark_dirty)
	_visual_editor.status_changed.connect(func(msg: String, is_warn: bool) -> void:
		status_changed.emit(msg, is_warn)
	)


func _populate_dropdowns() -> void:
	_subject_opt.clear()
	for i in range(_subject_entries.size()):
		_subject_opt.add_item(_format_subject_item(i))
	if _soul_editor != null:
		_soul_editor.populate_dropdown()
	if _stats_editor != null:
		_stats_editor.populate_vessels(_data.vessels)


func _format_subject_item(idx: int) -> String:
	var s := _subject_entries[idx]
	if String(s.get("kind", "")) == "player":
		var ch := s.get("char_def") as CharacterDefinition
		return "[Player] %s (%s)" % [ch.display_name, String(ch.id)]
	var entry: Dictionary = s.get("entry", {})
	var m := entry.get("resource") as MonsterData
	var tag: String = (
			"[Friend]"
			if m.unit_kind == MonsterData.UnitKind.FRIEND
			else ("[Both]" if m.unit_kind == MonsterData.UnitKind.BOTH else "[Enemy]")
	)
	var disp: String = m.display_name if not m.display_name.is_empty() else String(entry.get("id", ""))
	return "%s %s (%s)" % [tag, disp, String(entry.get("id", ""))]


func _refresh_subject_dropdown_label(idx: int) -> void:
	if idx >= 0 and idx < _subject_opt.item_count:
		_subject_opt.set_item_text(idx, _format_subject_item(idx))


func _sync_ui_from_player(ch: CharacterDefinition) -> void:
	if _soul_editor != null:
		_soul_editor.visible = false
	_stats_editor.sync_from_player(ch)
	_visual_editor.sync_from_player(ch)
	_audit_label.text = "主角模式"
	_audit_label.add_theme_color_override("font_color", MonsterStatsEditor.FRIEND_COLOR)


func _sync_ui_from_monster() -> void:
	var m := current_monster()
	if m == null:
		return
	if _soul_editor != null:
		_soul_editor.visible = true
		_soul_editor.set_monster(m)
	_stats_editor.sync_from_monster(m)
	_visual_editor.sync_from_monster(m)
	_refresh_audit()


func _mark_dirty(is_dirty: bool = true) -> void:
	_dirty = is_dirty
	dirty_changed.emit(_dirty)
	if _save_btn != null:
		_save_btn.text = "保存 .tres *" if _dirty else "保存 .tres"
		_save_btn.modulate = WorkbenchTheme.WARN_COLOR if _dirty else Color.WHITE
	if current_monster() != null:
		_refresh_audit()


func _refresh_audit() -> void:
	if _audit_label == null or current_monster() == null:
		return
	var warnings := _data.collect_audit_warnings(current_monster())
	if warnings.is_empty():
		_audit_label.text = "✓ 校验通过"
		_audit_label.add_theme_color_override("font_color", WorkbenchTheme.OK_COLOR)
		_audit_label.tooltip_text = "所有基础字段、图标、3D 模型、动画与魂灵均已配置"
	else:
		_audit_label.text = "⚠ %d 项提示" % warnings.size()
		_audit_label.add_theme_color_override("font_color", WorkbenchTheme.WARN_COLOR)
		_audit_label.tooltip_text = "\n".join(warnings)


func _apply_visual_edit(
		label: String,
		merge_key: String,
		apply_fn: Callable,
		refresh_stage: bool = true
) -> void:
	var before := _capture_visual_snapshot()
	apply_fn.call()
	_undo_stack.push(label, before, _capture_visual_snapshot(), merge_key)
	if refresh_stage:
		_stage.refresh_visuals()
		_visual_editor.refresh_top_height_label()
	_mark_dirty()


func _on_body_radius_changed(v: float) -> void:
	var m := current_monster()
	if m == null:
		return
	_apply_visual_edit("调整碰撞半径", "body_radius", func() -> void: m.body_radius = v)


func _on_visual_scale_changed(v: float) -> void:
	_apply_visual_edit("调整视觉缩放", "visual_scale", func() -> void:
		var m := current_monster()
		if m != null:
			m.visual_scale = v
		else:
			var ch := _current_player_def()
			if ch != null and ch.profile != null:
				ch.profile.visual_scale = v
	)


func _on_hit_height_changed(v: float) -> void:
	var m := current_monster()
	if m == null:
		return
	_apply_visual_edit("调整受击高度", "hit_height", func() -> void: m.hit_height = v)


func _on_debris_color_changed(c: Color) -> void:
	var m := current_monster()
	if m == null:
		return
	_apply_visual_edit("调整碎块颜色", "debris_color", func() -> void: m.debris_color = c, false)


func _on_reset_visual_pressed() -> void:
	var before := _capture_visual_snapshot()
	var m := current_monster()
	if m != null:
		var def := MonsterData.new()
		m.visual_scale = def.visual_scale
		m.hit_height = def.hit_height
		_sync_ui_from_monster()
	else:
		var ch := _current_player_def()
		if ch != null and ch.profile != null:
			ch.profile.visual_scale = 1.0
			_sync_ui_from_player(ch)
	var pushed := _undo_stack.push("重置 3D 表现标定", before, _capture_visual_snapshot())
	if not pushed:
		status_changed.emit("3D 表现标定已是默认值", false)
		return
	_stage.refresh_visuals()
	_mark_dirty()
	action_toast_requested.emit("已重置 3D 表现标定", "info", "撤销", undo_last, 4.5)


func _on_save_attached_vessel(entry: Dictionary) -> void:
	var res := _data.save_vessel(entry)
	if bool(res.get("ok", false)):
		status_changed.emit(String(res.get("message", "已保存魂器")), false)
	else:
		status_changed.emit(String(res.get("message", "保存魂器失败")), true)


func _on_save_pressed() -> void:
	var s := _current_subject()
	if String(s.get("kind", "")) == "player":
		var ch := _current_player_def()
		if ch != null and ch.profile != null and not ch.profile.resource_path.is_empty():
			var err := ResourceSaver.save(ch.profile, ch.profile.resource_path)
			if err == OK:
				_mark_dirty(false)
				status_changed.emit("已保存主角配置 %s" % ch.profile.resource_path.get_file(), false)
			else:
				status_changed.emit("保存主角配置失败 (err=%d)" % err, true)
		return
	var entry: Dictionary = s.get("entry", {})
	var res := _data.save_monster(entry)
	if bool(res.get("ok", false)):
		_mark_dirty(false)
		status_changed.emit(String(res.get("message", "保存成功")), false)
	else:
		status_changed.emit(String(res.get("message", "保存失败")), true)


func _on_monster_created(res: Dictionary) -> void:
	var new_id := String(res.get("id", ""))
	reload_subjects(0)
	for i in range(_subject_entries.size()):
		var s := _subject_entries[i]
		var entry_id := String((s.get("entry", {}) as Dictionary).get("id", ""))
		if String(s.get("kind", "")) == "monster" and entry_id == new_id:
			select_subject(i)
			break
	status_changed.emit(String(res.get("message", "创建成功")), false)


func _capture_visual_snapshot() -> Dictionary:
	var m := current_monster()
	if m != null:
		return {
			"kind": "monster",
			"visual_scale": m.visual_scale,
			"hit_height": m.hit_height,
			"body_radius": m.body_radius,
			"debris_color": m.debris_color,
		}
	var ch := _current_player_def()
	if ch != null and ch.profile != null:
		return {
			"kind": "player",
			"visual_scale": ch.profile.visual_scale,
		}
	return {}


func _apply_visual_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	if String(snap.get("kind", "")) == "monster":
		var m := current_monster()
		if m == null:
			return
		m.visual_scale = float(snap.get("visual_scale", m.visual_scale))
		m.hit_height = float(snap.get("hit_height", m.hit_height))
		m.body_radius = float(snap.get("body_radius", m.body_radius))
		m.debris_color = snap.get("debris_color", m.debris_color) as Color
		_sync_ui_from_monster()
	else:
		var ch := _current_player_def()
		if ch == null or ch.profile == null:
			return
		ch.profile.visual_scale = float(snap.get("visual_scale", ch.profile.visual_scale))
		_sync_ui_from_player(ch)
	_stage.refresh_visuals()
	_visual_editor.refresh_top_height_label()
	_mark_dirty()
