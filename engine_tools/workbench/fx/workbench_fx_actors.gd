class_name WorkbenchFxActors
extends RefCounted

signal status_changed(msg: String, is_warn: bool)
signal open_player_requested(character_id: StringName)
signal open_vessel_requested(vessel_id: String)
signal open_monster_requested(monster_idx: int)

const ThemeLib := preload("res://engine_tools/workbench/ui/workbench_theme.gd")
const StudioData := preload("res://engine_tools/workbench/monster/workbench_monster_data.gd")
const StudioStage := preload("res://engine_tools/workbench/workbench_stage.gd")

const SUB_COLOR := Color(0.72, 0.78, 0.86, 1.0)
const LABEL_WIDTH: float = 36.0

var _data: StudioData
var _stage: StudioStage
var _characters: Array[CharacterDefinition] = []
var _char_idx: int = 0
var _vessel_id: String = ""
var _vessel_initialized: bool = false
var _target_monster_idx: int = 0

var _char_opt: OptionButton
var _vessel_opt: OptionButton
var _target_opt: OptionButton


func setup(data: StudioData, stage: StudioStage) -> void:
	_data = data
	_stage = stage
	_characters.clear()
	for ch in CharacterCatalog.all():
		if ch != null and ch.profile != null:
			_characters.append(ch)
	_target_monster_idx = _default_target_monster_idx()


func build_controls(vbox: VBoxContainer) -> void:
	_char_opt = _add_selector_row(
			vbox,
			"角色",
			"选择左侧施法主角（小修女 / 兔人 / 狼女等）",
			"跳到「怪物/主角」标定当前主角",
			_on_char_selected
	)
	_bind_jump(_char_opt, _on_jump_player)
	_vessel_opt = _add_selector_row(
			vbox,
			"魂器",
			"选择主角身旁环绕的魂器（可选「不挂载」）",
			"跳到「魂器 Vessel」编辑当前挂载的魂器",
			_on_vessel_selected
	)
	_bind_jump(_vessel_opt, _on_jump_vessel)
	_target_opt = _add_selector_row(
			vbox,
			"靶子",
			"选择右侧受击怪物靶子（验证不同体型与受击高度）",
			"跳到「怪物/主角」编辑当前靶子的受击高度",
			_on_target_selected
	)
	_bind_jump(_target_opt, _on_jump_monster)
	_populate_all()


func apply_all(preferred_char_id: StringName = &"") -> void:
	if preferred_char_id != &"":
		_select_char_index_by_id(preferred_char_id)
	_populate_all()
	_apply_character()
	_apply_vessel()
	_apply_target_monster()


func select_character_by_id(char_id: StringName) -> bool:
	if not _select_char_index_by_id(char_id):
		return false
	if _char_opt != null and _char_idx >= 0 and _char_idx < _char_opt.item_count:
		_char_opt.select(_char_idx)
	_apply_character()
	_apply_vessel()
	return true


func select_vessel_by_id(vessel_id: String) -> bool:
	if vessel_id.is_empty():
		_vessel_id = ""
		if _vessel_opt != null and _vessel_opt.item_count > 0:
			_vessel_opt.select(0)
		_apply_vessel()
		return true
	var v_idx := _find_vessel_index(vessel_id)
	if v_idx < 0:
		return false
	_vessel_id = vessel_id
	_vessel_initialized = true
	if _vessel_opt != null and v_idx + 1 < _vessel_opt.item_count:
		_vessel_opt.select(v_idx + 1)
	_apply_vessel()
	return true


func current_character_id() -> StringName:
	if _char_idx < 0 or _char_idx >= _characters.size():
		return &""
	return _characters[_char_idx].id


func current_vessel_id() -> String:
	return _vessel_id


func _add_selector_row(
		vbox: VBoxContainer,
		label_text: String,
		opt_tip: String,
		jump_tip: String,
		on_selected: Callable
) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	vbox.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	lbl.add_theme_color_override("font_color", SUB_COLOR)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.clip_text = true
	opt.focus_mode = Control.FOCUS_NONE
	opt.tooltip_text = opt_tip
	opt.item_selected.connect(on_selected)
	row.add_child(opt)

	var jump_btn := Button.new()
	jump_btn.text = "↗"
	jump_btn.focus_mode = Control.FOCUS_NONE
	jump_btn.tooltip_text = jump_tip
	ThemeLib.apply_chip_button_style(jump_btn)
	row.add_child(jump_btn)
	opt.set_meta("jump_btn", jump_btn)
	return opt


func _bind_jump(opt: OptionButton, on_jump: Callable) -> void:
	var jump_btn := opt.get_meta("jump_btn") as Button
	if jump_btn != null:
		jump_btn.pressed.connect(on_jump)


func _populate_all() -> void:
	_populate_characters()
	_populate_vessels()
	_populate_targets()


func _populate_characters() -> void:
	if _char_opt == null:
		return
	_char_opt.clear()
	if _characters.is_empty():
		return
	for ch in _characters:
		var cname := ch.display_name if not ch.display_name.is_empty() else String(ch.id)
		_char_opt.add_item(cname)
	_char_idx = clampi(_char_idx, 0, _characters.size() - 1)
	_char_opt.select(_char_idx)


func _populate_vessels() -> void:
	if _vessel_opt == null:
		return
	_vessel_opt.clear()
	_vessel_opt.add_item("不挂载")
	if _data != null:
		for entry in _data.vessels:
			_vessel_opt.add_item(_format_vessel_label(entry))
	if not _vessel_initialized:
		_vessel_initialized = true
		if _data != null and not _data.vessels.is_empty():
			_vessel_id = String(_data.vessels[0].get("id", ""))
		else:
			_vessel_id = ""
	if _vessel_id.is_empty():
		_vessel_opt.select(0)
		return
	var v_idx := _find_vessel_index(_vessel_id)
	if v_idx >= 0:
		_vessel_opt.select(v_idx + 1)
	else:
		_vessel_id = ""
		_vessel_opt.select(0)


func _populate_targets() -> void:
	if _target_opt == null:
		return
	_target_opt.clear()
	if _data == null or _data.monsters.is_empty():
		return
	for entry in _data.monsters:
		_target_opt.add_item(_format_monster_label(entry))
	_target_monster_idx = clampi(_target_monster_idx, 0, _data.monsters.size() - 1)
	_target_opt.select(_target_monster_idx)


func _on_char_selected(idx: int) -> void:
	if idx < 0 or idx >= _characters.size():
		return
	_char_idx = idx
	_apply_character()
	_apply_vessel()
	status_changed.emit("已切换施法角色：%s" % _current_char_label(), false)


func _on_vessel_selected(idx: int) -> void:
	_vessel_initialized = true
	if idx <= 0 or _data == null or idx - 1 >= _data.vessels.size():
		_vessel_id = ""
	else:
		_vessel_id = String(_data.vessels[idx - 1].get("id", ""))
	_apply_vessel()
	status_changed.emit("已切换挂载魂器：%s" % _current_vessel_label(), false)


func _on_target_selected(idx: int) -> void:
	if _data == null or idx < 0 or idx >= _data.monsters.size():
		return
	_target_monster_idx = idx
	_apply_target_monster()
	status_changed.emit("已切换受击靶子：%s" % _current_target_label(), false)


func _on_jump_player() -> void:
	var cid := current_character_id()
	if cid != &"":
		open_player_requested.emit(cid)


func _on_jump_vessel() -> void:
	if _vessel_id.is_empty():
		status_changed.emit("请先选择一个挂载魂器", true)
		return
	open_vessel_requested.emit(_vessel_id)


func _on_jump_monster() -> void:
	open_monster_requested.emit(_target_monster_idx)


func _apply_character() -> void:
	if _stage == null:
		return
	var profile: PlayerProfile = null
	if _char_idx >= 0 and _char_idx < _characters.size():
		profile = _characters[_char_idx].profile
	_stage.set_player_profile(profile)
	if _char_opt != null and _char_idx >= 0 and _char_idx < _char_opt.item_count:
		_char_opt.select(_char_idx)


func _apply_vessel() -> void:
	if _stage == null:
		return
	var vessel: SoulVesselData = null
	if not _vessel_id.is_empty() and _data != null:
		var v_idx := _find_vessel_index(_vessel_id)
		if v_idx >= 0:
			vessel = _data.vessels[v_idx].get("resource") as SoulVesselData
	_stage.set_attached_vessel(vessel)


func _apply_target_monster() -> void:
	if _stage != null:
		var m: MonsterData = null
		if _data != null and _target_monster_idx >= 0 and _target_monster_idx < _data.monsters.size():
			m = _data.monsters[_target_monster_idx].get("resource") as MonsterData
		_stage.set_dummy_monster(m)
	if (
			_target_opt != null
			and _target_monster_idx >= 0
			and _target_monster_idx < _target_opt.item_count
	):
		_target_opt.select(_target_monster_idx)


func _select_char_index_by_id(char_id: StringName) -> bool:
	for i in range(_characters.size()):
		if _characters[i].id == char_id:
			_char_idx = i
			return true
	return false


func _find_vessel_index(vessel_id: String) -> int:
	if _data == null or vessel_id.is_empty():
		return -1
	for i in range(_data.vessels.size()):
		if String(_data.vessels[i].get("id", "")) == vessel_id:
			return i
	return -1


func _default_target_monster_idx() -> int:
	if _data == null:
		return 0
	for i in range(_data.monsters.size()):
		if String(_data.monsters[i].get("id", "")) == "green_slime_monster":
			return i
	return 0


func _format_vessel_label(entry: Dictionary) -> String:
	var v := entry.get("resource") as SoulVesselData
	if v != null and not v.item_name.is_empty():
		return v.item_name
	return String(entry.get("id", "—"))


func _format_monster_label(entry: Dictionary) -> String:
	var m := entry.get("resource") as MonsterData
	if m != null and not m.display_name.is_empty():
		return m.display_name
	return String(entry.get("id", "—"))


func _current_char_label() -> String:
	if _char_idx < 0 or _char_idx >= _characters.size():
		return "—"
	var ch := _characters[_char_idx]
	return ch.display_name if not ch.display_name.is_empty() else String(ch.id)


func _current_vessel_label() -> String:
	if _vessel_id.is_empty():
		return "不挂载"
	var v_idx := _find_vessel_index(_vessel_id)
	if v_idx < 0 or _data == null:
		return "—"
	return _format_vessel_label(_data.vessels[v_idx])


func _current_target_label() -> String:
	if _data == null or _target_monster_idx < 0 or _target_monster_idx >= _data.monsters.size():
		return "—"
	return _format_monster_label(_data.monsters[_target_monster_idx])
