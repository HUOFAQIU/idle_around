class_name WorkbenchSection
extends VBoxContainer

const ThemeLib := preload("res://engine_tools/workbench/ui/workbench_theme.gd")

var content: VBoxContainer
var _title: String = ""
var _badge_text: String = ""
var _expanded: bool = true
var _header_btn: Button
var _badge_lbl: Label


func _init(title: String = "", expanded: bool = true, badge: String = "") -> void:
	_title = title
	_expanded = expanded
	_badge_text = badge
	add_theme_constant_override("separation", 5)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 6)
	add_child(header_row)

	_header_btn = Button.new()
	_header_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_header_btn.focus_mode = Control.FOCUS_NONE
	_header_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeLib.apply_chip_button_style(_header_btn, ThemeLib.TITLE_COLOR)
	_header_btn.add_theme_color_override("font_color", ThemeLib.TITLE_COLOR)
	_header_btn.add_theme_font_size_override("font_size", 13)
	_header_btn.pressed.connect(toggle)
	header_row.add_child(_header_btn)

	_badge_lbl = Label.new()
	_badge_lbl.add_theme_font_size_override("font_size", 11)
	_badge_lbl.add_theme_color_override("font_color", ThemeLib.SUB_COLOR)
	header_row.add_child(_badge_lbl)

	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	add_child(content)

	_sync_header()


func toggle() -> void:
	set_expanded(not _expanded)


func set_expanded(on: bool) -> void:
	_expanded = on
	_sync_header()


func is_expanded() -> bool:
	return _expanded


func set_badge(text: String, color: Color = ThemeLib.SUB_COLOR) -> void:
	_badge_text = text
	if _badge_lbl != null:
		_badge_lbl.text = text
		_badge_lbl.visible = not text.is_empty()
		_badge_lbl.add_theme_color_override("font_color", color)


func _sync_header() -> void:
	var arrow := "▾" if _expanded else "▸"
	if _header_btn != null:
		_header_btn.text = "%s %s" % [arrow, _title]
	if _badge_lbl != null:
		_badge_lbl.text = _badge_text
		_badge_lbl.visible = not _badge_text.is_empty()
	if content != null:
		content.visible = _expanded
