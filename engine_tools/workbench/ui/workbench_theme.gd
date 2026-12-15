class_name WorkbenchTheme
extends RefCounted

const PANEL_BG := Color(0.08, 0.10, 0.13, 0.90)
const PANEL_BG_DEEP := Color(0.06, 0.08, 0.11, 0.96)
const CAPSULE_BG := Color(0.08, 0.10, 0.14, 0.86)
const PANEL_BORDER := Color(0.28, 0.34, 0.43, 0.92)
const PANEL_BORDER_STRONG := Color(0.42, 0.52, 0.66, 0.96)
const TITLE_COLOR := Color(0.95, 0.88, 0.62, 1.0)
const TEXT_COLOR := Color(0.92, 0.94, 0.98, 1.0)
const SUB_COLOR := Color(0.68, 0.75, 0.84, 1.0)
const MUTED_COLOR := Color(0.50, 0.56, 0.66, 1.0)
const OK_COLOR := Color(0.45, 0.92, 0.58, 1.0)
const WARN_COLOR := Color(1.0, 0.78, 0.35, 1.0)
const ERR_COLOR := Color(1.0, 0.46, 0.46, 1.0)
const INFO_COLOR := Color(0.45, 0.88, 1.0, 1.0)
const ACTIVE_TAB_COLOR := Color(0.45, 0.90, 1.0, 1.0)
const ACTIVE_TAB_BG := Color(0.14, 0.24, 0.32, 0.95)
const IDLE_TAB_BG := Color(0.11, 0.14, 0.18, 0.72)
const HOVER_TAB_BG := Color(0.16, 0.20, 0.27, 0.90)
const CHIP_BG := Color(0.14, 0.17, 0.23, 0.92)
const TOGGLE_ON_BG := Color(0.16, 0.30, 0.38, 0.95)


static func make_panel_style(
		alpha: float = 0.90,
		radius: int = 6,
		pad_h: int = 10,
		pad_v: int = 6
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(PANEL_BG.r, PANEL_BG.g, PANEL_BG.b, alpha)
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func make_capsule_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = CAPSULE_BG
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.32)
	sb.shadow_size = 8
	return sb


static func apply_tab_button_style(btn: Button, active: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = ACTIVE_TAB_BG if active else IDLE_TAB_BG
	normal.border_color = ACTIVE_TAB_COLOR if active else Color(0.24, 0.29, 0.37, 0.75)
	normal.border_width_left = 1
	normal.border_width_right = 1
	normal.border_width_top = 1
	normal.border_width_bottom = 2 if active else 1
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ACTIVE_TAB_BG.lightened(0.08) if active else HOVER_TAB_BG

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = ACTIVE_TAB_BG

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", ACTIVE_TAB_COLOR if active else TEXT_COLOR)
	btn.add_theme_color_override("font_hover_color", ACTIVE_TAB_COLOR if active else Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", ACTIVE_TAB_COLOR)


static func apply_chip_button_style(btn: Button, accent: Color = ACTIVE_TAB_COLOR) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = CHIP_BG
	normal.border_color = Color(0.26, 0.32, 0.42, 0.85)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 3
	normal.content_margin_bottom = 3

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = HOVER_TAB_BG
	hover.border_color = PANEL_BORDER_STRONG

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = TOGGLE_ON_BG
	pressed.border_color = accent

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", SUB_COLOR)
	btn.add_theme_color_override("font_hover_color", TEXT_COLOR)
	btn.add_theme_color_override("font_pressed_color", accent)


static func make_toast_style(kind: String) -> StyleBoxFlat:
	var accent := OK_COLOR
	match kind:
		"warn":
			accent = WARN_COLOR
		"error":
			accent = ERR_COLOR
		"info":
			accent = INFO_COLOR
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG_DEEP
	sb.border_color = accent
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	sb.shadow_size = 10
	return sb


static func make_palette_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG_DEEP
	sb.border_color = PANEL_BORDER_STRONG
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 18
	return sb


static func make_badge_style(bg: Color = CHIP_BG, border: Color = PANEL_BORDER) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	return sb


class NumericRange:
	var minimum: float
	var maximum: float
	var step: float
	var initial: float

	func _init(low: float, high: float, increment: float, value: float = 0.0) -> void:
		minimum = low
		maximum = high
		step = increment
		initial = value
