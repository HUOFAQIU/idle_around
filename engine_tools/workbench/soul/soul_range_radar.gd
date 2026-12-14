@tool
extends Control

const BG_COLOR := Color(0.09, 0.11, 0.14, 0.96)
const BORDER_COLOR := Color(0.24, 0.28, 0.36, 0.90)
const RING_IDLE_COLOR := Color(0.30, 0.35, 0.44, 0.45)
const NEAR_COLOR := Color(0.32, 0.84, 1.0, 1.0)
const MID_COLOR := Color(1.0, 0.84, 0.34, 1.0)
const FAR_COLOR := Color(0.96, 0.50, 0.36, 1.0)
const PLAYER_COLOR := Color(0.35, 0.94, 1.0, 1.0)
const TEXT_DIM := Color(0.66, 0.72, 0.82, 1.0)

var _ring_mask: int = 0


func _ready() -> void:
	custom_minimum_size = Vector2(0, 148)


func set_ring_mask(mask: int) -> void:
	var clean := mask & NineRings.ALL_RINGS_MASK
	if _ring_mask == clean:
		return
	_ring_mask = clean
	queue_redraw()


func _tier_color(ring: int) -> Color:
	if ring <= 3:
		return NEAR_COLOR
	if ring <= 6:
		return MID_COLOR
	return FAR_COLOR


func _draw_ring_band(
		center: Vector2,
		inner_r: float,
		outer_r: float,
		fill_col: Color,
		stroke_col: Color
) -> void:
	var segs: int = 48
	var outer_pts := PackedVector2Array()
	outer_pts.resize(segs + 1)
	for i in range(segs + 1):
		var ang := TAU * float(i) / float(segs)
		outer_pts[i] = center + Vector2(cos(ang), sin(ang)) * outer_r
	if inner_r <= 0.5:
		draw_colored_polygon(outer_pts, fill_col)
	else:
		var inner_pts := PackedVector2Array()
		inner_pts.resize(segs + 1)
		for i in range(segs + 1):
			var ang := TAU * float(i) / float(segs)
			inner_pts[i] = center + Vector2(cos(ang), sin(ang)) * inner_r
		for i in range(segs):
			var quad := PackedVector2Array([inner_pts[i], outer_pts[i], outer_pts[i + 1], inner_pts[i + 1]])
			draw_colored_polygon(quad, fill_col)
	draw_arc(center, outer_r, 0.0, TAU, segs, stroke_col, 1.4, true)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, BG_COLOR, true)
	draw_rect(rect, BORDER_COLOR, false, 1.0)

	var radar_r := minf(size.y * 0.42, 58.0)
	var center := Vector2(radar_r + 16.0, size.y * 0.5)
	var step_px := radar_r / float(NineRings.RING_COUNT + 1)
	var is_unlimited := _ring_mask <= 0 or _ring_mask == NineRings.ALL_RINGS_MASK

	for r in range(NineRings.RING_COUNT, 0, -1):
		var inner_r := float(r) * step_px
		var outer_r := float(r + 1) * step_px
		var active := is_unlimited or NineRings.mask_contains_ring(_ring_mask, r)
		var tc := _tier_color(r)
		if active:
			var alpha := 0.14 if is_unlimited else 0.24
			var stroke_a := 0.42 if is_unlimited else 0.85
			_draw_ring_band(
					center,
					inner_r,
					outer_r,
					Color(tc.r, tc.g, tc.b, alpha),
					Color(tc.r, tc.g, tc.b, stroke_a)
			)
		else:
			draw_arc(center, outer_r, 0.0, TAU, 40, RING_IDLE_COLOR, 0.9, true)

	draw_arc(center, step_px, 0.0, TAU, 36, Color(0.86, 0.92, 0.96, 0.50), 1.0, true)
	draw_circle(center, 3.2, PLAYER_COLOR)

	var fnt := get_theme_default_font()
	var fs: int = 12
	var lx := center.x + radar_r + 16.0
	var y: float = 24.0
	var line_step: float = 19.0
	var label := NineRings.format_mask(_ring_mask)
	var title_col := NEAR_COLOR if not is_unlimited else TEXT_DIM
	draw_string(fnt, Vector2(lx, y), "使用范围：%s" % label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, title_col)
	y += line_step + 4.0
	draw_string(fnt, Vector2(lx, y), "● 中心蓝点：主角", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT_DIM)
	y += line_step
	draw_string(fnt, Vector2(lx, y), "◎ 近环 ( 近一，近三 )", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, NEAR_COLOR)
	y += line_step
	draw_string(fnt, Vector2(lx, y), "◎ 中环 ( 中一，中三 )", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, MID_COLOR)
	y += line_step
	draw_string(fnt, Vector2(lx, y), "◎ 远环 ( 远一，远三 )", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, FAR_COLOR)
	y += line_step
	draw_string(
			fnt,
			Vector2(lx, y),
			"环宽 d=%.0f · R=%.0f" % [NineRings.ring_width(), NineRings.base_radius],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			fs,
			TEXT_DIM
	)
