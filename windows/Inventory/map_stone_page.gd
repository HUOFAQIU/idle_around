class_name MapStonePage
extends Control

const CARD_BG_UNLOCKED := Color(0.14, 0.21, 0.27, 0.95)
const CARD_BG_LOCKED := Color(0.11, 0.12, 0.15, 0.85)
const BORDER_UNLOCKED := Color(0.32, 0.68, 0.92, 0.9)
const BORDER_LOCKED := Color(0.28, 0.30, 0.34, 0.7)
const TEXT_UNLOCKED := Color(0.92, 0.96, 1.0, 1.0)
const TEXT_LOCKED := Color(0.56, 0.60, 0.66, 1.0)
const TEXT_EFFECT := Color(0.56, 0.88, 0.72, 1.0)

var _grid: GridContainer


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "达成成就自动解锁修饰石，可在 05 面地图板插槽自由组合（不消耗）"
	header.add_theme_color_override("font_color", TEXT_LOCKED)
	vbox.add_child(header)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	vbox.add_child(_grid)

	MapBoard.stones_changed.connect(refresh)
	refresh()


func refresh() -> void:
	if _grid == null or not visible:
		return
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()

	for stone in MapStoneCatalog.get_all():
		_grid.add_child(_build_card(stone))


func _build_card(stone: MapStoneData) -> PanelContainer:
	var unlocked := MapBoard.is_stone_unlocked(stone.content_id)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(220, 148)

	var style := StyleBoxFlat.new()
	style.bg_color = CARD_BG_UNLOCKED if unlocked else CARD_BG_LOCKED
	style.border_color = BORDER_UNLOCKED if unlocked else BORDER_LOCKED
	style.set_border_width_all(2 if unlocked else 1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	card.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)

	if stone.icon != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = stone.icon
		icon_rect.custom_minimum_size = Vector2(32, 32)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.modulate = Color.WHITE if unlocked else TEXT_LOCKED
		top.add_child(icon_rect)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title_box)

	var name_lbl := Label.new()
	name_lbl.text = stone.display_name
	name_lbl.add_theme_color_override("font_color", TEXT_UNLOCKED if unlocked else TEXT_LOCKED)
	title_box.add_child(name_lbl)

	var status_lbl := Label.new()
	if unlocked:
		status_lbl.text = "已解锁"
		status_lbl.add_theme_color_override("font_color", TEXT_EFFECT)
	else:
		var prog := MapBoard.get_stone_progress(stone)
		status_lbl.text = "未解锁（%d/%d）" % [prog.x, prog.y]
		status_lbl.add_theme_color_override("font_color", TEXT_LOCKED)
	title_box.add_child(status_lbl)

	var effects := stone.summary_lines()
	var detail_lbl := Label.new()
	detail_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if unlocked:
		detail_lbl.text = "\n".join(effects) if not effects.is_empty() else stone.description
		detail_lbl.add_theme_color_override("font_color", TEXT_EFFECT)
	else:
		detail_lbl.text = "解锁条件：%s\n效果：%s" % [stone.unlock_hint, "、".join(effects)]
		detail_lbl.add_theme_color_override("font_color", TEXT_LOCKED)
	box.add_child(detail_lbl)

	return card
