class_name MonsterCreateDialog
extends RefCounted

signal created(result: Dictionary)

var _data: WorkbenchMonsterData
var _dialog: PanelContainer
var _new_id_edit: LineEdit
var _new_name_edit: LineEdit
var _new_kind_opt: OptionButton
var _new_tier_opt: OptionButton
var _new_err_label: Label


func build(host: Control, data: WorkbenchMonsterData) -> void:
	_data = data
	_dialog = PanelContainer.new()
	_dialog.visible = false
	_dialog.z_index = 60
	_dialog.add_theme_stylebox_override("panel", WorkbenchTheme.make_panel_style(0.88, 6, 10, 8))
	host.add_child(_dialog)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(380, 0)
	vbox.add_theme_constant_override("separation", 8)
	_dialog.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title_lbl := Label.new()
	title_lbl.text = "新建怪物 / 伙伴"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_color_override("font_color", MonsterStatsEditor.TITLE_COLOR)
	hdr.add_child(title_lbl)
	var x_btn := Button.new()
	x_btn.text = "×"
	x_btn.pressed.connect(func() -> void: _dialog.visible = false)
	hdr.add_child(x_btn)

	_new_id_edit = LineEdit.new()
	_new_id_edit.placeholder_text = "英文 ID（如 fire_wolf，自动补 _monster）"
	vbox.add_child(_new_id_edit)

	_new_name_edit = LineEdit.new()
	_new_name_edit.placeholder_text = "显示名（如 烈焰狼）"
	vbox.add_child(_new_name_edit)

	_new_kind_opt = MonsterStatsEditor.add_option_row(
			vbox, "阵营类型", MonsterStatsEditor.UNIT_KIND_LABELS, func(_i: int) -> void: pass
	)
	_new_tier_opt = MonsterStatsEditor.add_option_row(
			vbox, "阶位 Tier", MonsterStatsEditor.TIER_LABELS, func(_i: int) -> void: pass
	)

	_new_err_label = Label.new()
	_new_err_label.add_theme_color_override("font_color", WorkbenchTheme.WARN_COLOR)
	vbox.add_child(_new_err_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)
	var cancel_btn := Button.new()
	cancel_btn.text = "取消"
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_btn.pressed.connect(func() -> void: _dialog.visible = false)
	btn_row.add_child(cancel_btn)
	var ok_btn := Button.new()
	ok_btn.text = "创建并注册 mod.json"
	ok_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok_btn.pressed.connect(_on_confirm_create)
	btn_row.add_child(ok_btn)


func open(viewport_size: Vector2) -> void:
	_new_id_edit.text = ""
	_new_name_edit.text = ""
	_new_kind_opt.select(0)
	_new_tier_opt.select(0)
	_new_err_label.text = ""
	_dialog.size = Vector2(400, 250)
	_dialog.position = (viewport_size - _dialog.size) * 0.5
	_dialog.visible = true


func _on_confirm_create() -> void:
	if _data == null:
		return
	var res := _data.create_new_monster(
			_new_id_edit.text,
			_new_name_edit.text,
			_new_kind_opt.selected as MonsterData.UnitKind,
			_new_tier_opt.selected as MonsterData.Tier
	)
	if not bool(res.get("ok", false)):
		_new_err_label.text = String(res.get("message", "创建失败"))
		return
	_dialog.visible = false
	created.emit(res)
