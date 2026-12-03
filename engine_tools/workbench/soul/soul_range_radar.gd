@tool
extends Control

const BG_COLOR := Color(0.09, 0.11, 0.14, 0.96)
const BORDER_COLOR := Color(0.24, 0.28, 0.36, 0.90)
const REF_MELEE_COLOR := Color(0.50, 0.55, 0.62, 0.55)
const REF_SCREEN_COLOR := Color(0.42, 0.64, 0.85, 0.50)
const REF_SPAWN_COLOR := Color(0.85, 0.56, 0.30, 0.20)
const REF_SPAWN_RING := Color(0.88, 0.60, 0.34, 0.55)
const RANGE_FILL_COLOR := Color(0.28, 0.80, 0.96, 0.18)
const RANGE_STROKE_COLOR := Color(0.35, 0.86, 1.0, 0.95)
const PLAYER_COLOR := Color(0.32, 0.88, 1.0, 1.0)
const TEXT_DIM := Color(0.62, 0.68, 0.78, 1.0)

const RANGE_MELEE: float = 32.0
const RANGE_SCREEN: float = 132.0
const RANGE_SPAWN_MIN: float = 205.0
const RANGE_SPAWN_MAX: float = 247.0
const DEFAULT_MAX_SCALE: float = 360.0

var _range_value: float = 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(0, 148)


func set_range_value(value: float) -> void:
	if is_equal_approx(_range_value, value):
		return
	_range_value = value
	queue_redraw()


func _to_px(logic_r: float, max_logic: float, radar_r: float) -> float:
	return clampf(logic_r / max_logic, 0.0, 1.0) * radar_r


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, BG_COLOR, true)
	draw_rect(rect, BORDER_COLOR, false, 1.0)

	var radar_r := minf(size.y * 0.42, 58.0)
	var center := Vector2(radar_r + 16.0, size.y * 0.5)
	var max_logic := maxf(DEFAULT_MAX_SCALE, _range_value * 1.08)

	var spawn_in := _to_px(RANGE_SPAWN_MIN, max_logic, radar_r)
	var spawn_out := _to_px(RANGE_SPAWN_MAX, max_logic, radar_r)
	draw_circle(center, spawn_out, REF_SPAWN_COLOR)
	draw_circle(center, spawn_in, BG_COLOR)
	draw_arc(center, spawn_in, 0.0, TAU, 40, REF_SPAWN_RING, 1.0, true)
	draw_arc(center, spawn_out, 0.0, TAU, 40, REF_SPAWN_RING, 1.0, true)

	draw_arc(center, _to_px(RANGE_SCREEN, max_logic, radar_r), 0.0, TAU, 40, REF_SCREEN_COLOR, 1.0, true)
	draw_arc(center, _to_px(RANGE_MELEE, max_logic, radar_r), 0.0, TAU, 28, REF_MELEE_COLOR, 1.0, true)

	if _range_value > 0.0:
		var cur_px := _to_px(_range_value, max_logic, radar_r)
		draw_circle(center, cur_px, RANGE_FILL_COLOR)
		draw_arc(center, cur_px, 0.0, TAU, 48, RANGE_STROKE_COLOR, 2.0, true)

	draw_circle(center, 3.5, PLAYER_COLOR)

	var fnt := get_theme_default_font()
	var fs := 12
	var lx := center.x + radar_r + 16.0
	var y := 24.0
	var step := 19.0
	var meters := _range_value * 0.095
	var tier := _range_tier_label(_range_value)
	var title_txt := (
		"射程: %.0f（%.1fm · %s）" % [_range_value, meters, tier]
		if _range_value > 0.0
		else "射程: 0（无距离限制 / 被动）"
	)
	draw_string(fnt, Vector2(lx, y), title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, RANGE_STROKE_COLOR if _range_value > 0.0 else TEXT_DIM)
	y += step + 4.0
	draw_string(fnt, Vector2(lx, y), "● 中心蓝点：角色", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT_DIM)
	y += step
	draw_string(fnt, Vector2(lx, y), "○ 32：贴脸近战", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, REF_MELEE_COLOR)
	y += step
	draw_string(fnt, Vector2(lx, y), "○ 132：屏幕上下边缘", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, REF_SCREEN_COLOR)
	y += step
	draw_string(fnt, Vector2(lx, y), "◎ 205~247：刷怪出生圈", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, REF_SPAWN_RING)
	y += step
	draw_string(fnt, Vector2(lx, y), "○ 360：全屏超视距", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT_DIM)


func _range_tier_label(v: float) -> String:
	if v <= 45.0:
		return "贴脸近战"
	if v <= 120.0:
		return "中近"
	if v <= 190.0:
		return "中远"
	if v <= 260.0:
		return "刷怪圈/视距边"
	return "全屏超视距"
