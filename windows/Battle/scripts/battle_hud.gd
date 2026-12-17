class_name BattleHud
extends Control

signal toggle_weather_requested
signal reset_run_requested
signal resume_battle_requested

const HP_FRAME := Color(0.04, 0.04, 0.06, 0.88)
const SOLDIER_HP_BG := Color(0.16, 0.14, 0.12, 0.92)
const SOLDIER_HP_FILL := Color(0.32, 0.86, 0.96)
const SOLDIER_HP_LOW := Color(0.96, 0.34, 0.24)
const MOB_HP_FRAME := Color(0.04, 0.04, 0.06, 0.82)
const MOB_HP_FILL := Color(0.95, 0.42, 0.24)
const COL_PLAYER_RING := Color(0.10, 0.72, 1.0, 0.95)
const COL_MONSTER_RING := Color(1.0, 0.86, 0.24, 0.90)
const COL_RING_SEGS := 20

var _game: BattleSim
var _view_3d: BattleView3D

var ui_s: int = 3
var _perf_acc_t: float = 0.25
var _perf_sim_avg: float = 0.0
var _perf_batch_avg: float = 0.0

var _ic_sound: Texture2D
var _ic_mute: Texture2D

var _last_wave_text: String = ""
var _last_kills: int = -1
var _last_hp_cur: int = -1
var _last_hp_max: int = -1
var _last_mobs: int = -1
var _last_paused: int = -1
var _last_muted: int = -1
var _last_dof: int = -1
var _last_weather: String = ""
var _last_weather_tip: String = ""
var _last_banner: String = ""
var _last_pause_title: String = ""
var _last_pause_detail: String = ""
var _overlay_dirty: bool = true
var _hovered_ring_mask: int = 0
var _boss_banner_t: float = 0.0
var _last_boss_absorb_text: String = ""

@onready var overlay: Control = %WorldOverlay
@onready var hud_root: Control = %HudRoot
@onready var wave_lbl: Label = %WaveLabel
@onready var kills_lbl: Label = %KillsLabel
@onready var hp_lbl: Label = %HpLabel
@onready var mobs_lbl: Label = %MobsLabel
@onready var mute_btn: Button = %MuteBtn
@onready var dof_btn: Button = %DofBtn
@onready var weather_btn: Button = %WeatherBtn
@onready var perf_btn: Button = %PerfBtn
@onready var reset_btn: Button = %ResetBtn
@onready var perf_plate: PanelContainer = %PerfPlate
@onready var perf_line1: Label = %PerfLine1
@onready var perf_line2: Label = %PerfLine2
@onready var banner_lbl: Label = %BannerLabel
@onready var pause_overlay: Control = %PauseOverlay
@onready var pause_title_lbl: Label = %PauseTitle
@onready var pause_detail_lbl: Label = %PauseDetail
@onready var resume_btn: Button = %ResumeBtn
@onready var pause_restart_btn: Button = %PauseRestartBtn


func init_ui(game_ref: BattleSim, view_ref: BattleView3D) -> void:
	_game = game_ref
	_view_3d = view_ref

	var fnt := load("res://windows/Battle/assets/fonts/pixel9.fnt")
	if fnt is FontFile:
		var ff := fnt as FontFile
		ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		ff.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
		if ff.fallbacks.is_empty():
			var cjk := SystemFont.new()
			cjk.font_names = PackedStringArray([
				"Microsoft YaHei UI",
				"Microsoft YaHei",
				"Noto Sans SC",
				"Source Han Sans SC",
				"PingFang SC",
				"sans-serif",
			])
			ff.fallbacks = [cjk]

	_ic_sound = load("res://windows/Battle/assets/icons/sound.png")
	_ic_mute = load("res://windows/Battle/assets/icons/mute.png")

	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	overlay.draw.connect(_on_overlay_draw)
	mute_btn.pressed.connect(_game.toggle_mute)
	dof_btn.pressed.connect(_on_dof_pressed)
	weather_btn.pressed.connect(toggle_weather_requested.emit)
	perf_btn.pressed.connect(_on_perf_pressed)
	reset_btn.pressed.connect(reset_run_requested.emit)
	resume_btn.pressed.connect(resume_battle_requested.emit)
	pause_restart_btn.pressed.connect(reset_run_requested.emit)
	perf_plate.visible = false
	banner_lbl.visible = false
	pause_overlay.visible = false

	_sync_hud_layout()
	resized.connect(_sync_hud_layout)
	if Inventory != null:
		if not Inventory.sig_item_focused.is_connected(_on_item_focused):
			Inventory.sig_item_focused.connect(_on_item_focused)
		if not Inventory.sig_item_focus_lost.is_connected(_on_item_focus_lost):
			Inventory.sig_item_focus_lost.connect(_on_item_focus_lost)


func _sync_hud_layout() -> void:
	var win_sz := size
	ui_s = maxi(2, int(roundf(win_sz.y / 430.0)))
	var lw := win_sz.x / float(ui_s)
	var lh := win_sz.y / float(ui_s)
	hud_root.scale = Vector2(ui_s, ui_s)
	hud_root.size = Vector2(lw, lh)
	_overlay_dirty = true


func _on_dof_pressed() -> void:
	_view_3d.toggle_dof()
	_game.play_ui_click()


func _on_perf_pressed() -> void:
	perf_plate.visible = not perf_plate.visible
	perf_btn.text = "PERF*" if perf_plate.visible else "PERF"
	_perf_acc_t = 0.25
	_game.play_ui_click()


func _update_perf_overlay(dt: float) -> void:
	if not perf_plate.visible:
		return
	_perf_sim_avg = lerpf(_perf_sim_avg, _game.perf_sim_ms, 0.25)
	_perf_batch_avg = lerpf(_perf_batch_avg, _game.perf_batch_ms, 0.25)
	_perf_acc_t += dt
	if _perf_acc_t < 0.22:
		return
	_perf_acc_t = 0.0
	var fps := int(Engine.get_frames_per_second())
	var mons_n := _game.get_enemy_count()
	var kills_n := _game.kills
	var gpu_units := _game.get_gpu_unit_count()
	var vp_sz := _view_3d.get_viewport_size()
	perf_line1.text = "FPS %d · Mons %d · Kills %d · Units %d" % [fps, mons_n, kills_n, gpu_units]
	perf_line2.text = "CPU Sim %.1fms · Batch %.1fms · VP %dx%d" % [_perf_sim_avg, _perf_batch_avg, vp_sz.x, vp_sz.y]


func update_ui(
		dt: float,
		paused: bool,
		weather_text: String,
		weather_tip: String
) -> void:
	_update_stats()

	_update_toggles(paused)

	_update_weather(weather_text, weather_tip)
	_update_perf_overlay(dt)

	if not paused:
		_advance_boss_banner(dt)

	_update_pause_overlay()
	_update_banner()

	if not paused or _overlay_dirty:
		_overlay_dirty = false
		overlay.queue_redraw()


func _update_stats() -> void:
	var wave_text := _game.get_progress_label()
	if wave_text != _last_wave_text:
		_last_wave_text = wave_text
		wave_lbl.text = wave_text

	var kills := _game.kills
	if kills != _last_kills:
		_last_kills = kills
		kills_lbl.text = "%d" % kills

	var hp_cur := int(ceilf(_game.soldier_hp))
	var hp_max := int(_game.soldier_max_hp)
	if hp_cur != _last_hp_cur or hp_max != _last_hp_max:
		_last_hp_cur = hp_cur
		_last_hp_max = hp_max
		hp_lbl.text = "%d/%d" % [hp_cur, hp_max]

	var mobs := _game.get_enemy_count()
	if mobs != _last_mobs:
		_last_mobs = mobs
		mobs_lbl.text = "%d" % mobs


func _update_toggles(paused: bool) -> void:
	var paused_i := 1 if paused else 0
	if paused_i != _last_paused:
		_last_paused = paused_i
		_overlay_dirty = true

	var session := _game.get_battle_session()
	reset_btn.disabled = _is_reset_disabled(session)
	weather_btn.disabled = paused

	var muted_i := 1 if _game.muted else 0
	if muted_i != _last_muted:
		_last_muted = muted_i
		mute_btn.icon = _ic_mute if _game.muted else _ic_sound

	var dof_enabled := _view_3d.dof_enabled
	var dof_i := 1 if dof_enabled else 0
	if dof_i != _last_dof:
		_last_dof = dof_i
		dof_btn.text = "DOF:ON" if dof_enabled else "DOF:OFF"


func _is_reset_disabled(session: BattleSession) -> bool:
	return (
			session == null
			or session.session_state == BattleSession.SessionState.STOPPED
			or session.is_adjusting()
	)


func _update_weather(weather_text: String, weather_tip: String) -> void:
	if weather_text != _last_weather:
		_last_weather = weather_text
		weather_btn.text = weather_text

	if weather_tip != _last_weather_tip:
		_last_weather_tip = weather_tip
		weather_btn.tooltip_text = weather_tip


func _advance_boss_banner(dt: float) -> void:
	var absorb_text := _game.get_boss_absorb_banner()
	if absorb_text != _last_boss_absorb_text:
		_last_boss_absorb_text = absorb_text
		_boss_banner_t = 3.5 if not absorb_text.is_empty() else 0.0
	if _boss_banner_t > 0.0:
		_boss_banner_t = maxf(0.0, _boss_banner_t - dt)


func _update_pause_overlay() -> void:
	var session := _game.get_battle_session()
	var paused_now := session != null and session.is_paused()
	if pause_overlay.visible != paused_now:
		pause_overlay.visible = paused_now
	if not paused_now:
		return
	var texts := _resolve_pause_texts(session)
	if texts[0] != _last_pause_title:
		_last_pause_title = texts[0]
		pause_title_lbl.text = texts[0]
	if texts[1] != _last_pause_detail:
		_last_pause_detail = texts[1]
		pause_detail_lbl.text = texts[1]
	resume_btn.visible = session.session_state == BattleSession.SessionState.RUNNING
	var adjusting := session.is_adjusting()
	resume_btn.disabled = adjusting
	pause_restart_btn.disabled = adjusting


func _resolve_pause_texts(session: BattleSession) -> Array[String]:
	match session.session_state:
		BattleSession.SessionState.MAP_CLEARED_WAIT:
			return [
				"MAP CLEARED · PAUSED",
				"ADJUSTING LOADOUT · RESTART %.1fs" % session.wait_remaining,
			]
		BattleSession.SessionState.PLAYER_DEAD_WAIT:
			return [
				"SOLDIER FALLEN · PAUSED",
				"ADJUSTING LOADOUT · RESPAWN %.1fs" % session.wait_remaining,
			]
		_:
			if session.is_adjusting():
				return ["PAUSED", "ADJUSTING LOADOUT"]
			if session.is_resume_countdown():
				return [
					"PAUSED",
					"NEW LOADOUT NEXT RUN · RESUME IN %ds"
					% session.auto_resume_remaining_seconds(),
				]
			return ["PAUSED", ""]


func _update_banner() -> void:
	var banner := _resolve_banner_text()
	if banner != _last_banner:
		_last_banner = banner
		banner_lbl.visible = not banner.is_empty()
		if not banner.is_empty():
			banner_lbl.text = banner


func _resolve_banner_text() -> String:
	var session := _game.get_battle_session()
	if session == null or session.is_paused():
		return ""
	match session.session_state:
		BattleSession.SessionState.PLAYER_DEAD_WAIT:
			return "SOLDIER FALLEN · RESPAWNING %.1fs" % session.wait_remaining
		BattleSession.SessionState.MAP_CLEARED_WAIT:
			return "MAP CLEARED · RESTARTING %.1fs" % session.wait_remaining
		BattleSession.SessionState.RUNNING:
			if _boss_banner_t > 0.0 and not _last_boss_absorb_text.is_empty():
				return _last_boss_absorb_text
			return ""
		_:
			return ""


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_F3:
			CombatTelemetry.show_colliders = not CombatTelemetry.show_colliders
			_overlay_dirty = true
			if overlay != null:
				overlay.queue_redraw()
			get_viewport().set_input_as_handled()


func _draw_ground_ring(center: Vector3, radius: float, color: Color, width: float) -> void:
	if radius <= 0.001:
		return
	var pts := PackedVector2Array()
	pts.resize(COL_RING_SEGS + 1)
	for i in range(COL_RING_SEGS + 1):
		var ang := TAU * float(i) / float(COL_RING_SEGS)
		var wp := Vector3(center.x + cos(ang) * radius, center.y + 0.06, center.z + sin(ang) * radius)
		pts[i] = _view_3d.world_to_screen(wp)
	overlay.draw_polyline(pts, color, width, false)


func _exit_tree() -> void:
	if Inventory != null:
		if Inventory.sig_item_focused.is_connected(_on_item_focused):
			Inventory.sig_item_focused.disconnect(_on_item_focused)
		if Inventory.sig_item_focus_lost.is_connected(_on_item_focus_lost):
			Inventory.sig_item_focus_lost.disconnect(_on_item_focus_lost)


func _on_item_focused(item_data: ItemData, _container_name: String) -> void:
	var mask: int = 0
	if item_data is SoulData:
		mask = (item_data as SoulData).use_ring_mask()
	if mask != _hovered_ring_mask:
		_hovered_ring_mask = mask
		_overlay_dirty = true
		if overlay != null:
			overlay.queue_redraw()


func _on_item_focus_lost(_item_data: ItemData) -> void:
	if _hovered_ring_mask != 0:
		_hovered_ring_mask = 0
		_overlay_dirty = true
		if overlay != null:
			overlay.queue_redraw()


func _draw_ground_ring_band(
		center: Vector3,
		radii: Vector2,
		fill_col: Color,
		line_col: Color,
		width: float
) -> void:
	var inner_r := radii.x
	var outer_r := radii.y
	var segs: int = 36
	var outer_pts := PackedVector2Array()
	outer_pts.resize(segs + 1)
	for i in range(segs + 1):
		var ang := TAU * float(i) / float(segs)
		var wp := Vector3(center.x + cos(ang) * outer_r, center.y + 0.05, center.z + sin(ang) * outer_r)
		outer_pts[i] = _view_3d.world_to_screen(wp)
	if inner_r <= 0.001:
		overlay.draw_colored_polygon(outer_pts, fill_col)
	else:
		var inner_pts := PackedVector2Array()
		inner_pts.resize(segs + 1)
		for i in range(segs + 1):
			var ang := TAU * float(i) / float(segs)
			var wp := Vector3(center.x + cos(ang) * inner_r, center.y + 0.05, center.z + sin(ang) * inner_r)
			inner_pts[i] = _view_3d.world_to_screen(wp)
		for i in range(segs):
			var quad := PackedVector2Array([inner_pts[i], outer_pts[i], outer_pts[i + 1], inner_pts[i + 1]])
			overlay.draw_colored_polygon(quad, fill_col)
		overlay.draw_polyline(inner_pts, line_col, width, false)
	overlay.draw_polyline(outer_pts, line_col, width, false)


func _on_overlay_draw() -> void:
	if _game == null or _view_3d == null:
		return
	var s := float(ui_s)

	_draw_hovered_rings(s)

	_draw_colliders(s)

	_draw_health_bars(s)

	if CombatTelemetry.show_damage_numbers and _game.damage_numbers != null:
		_game.damage_numbers.draw(overlay, _view_3d.world_to_screen, s)


func _draw_hovered_rings(s: float) -> void:
	if _hovered_ring_mask > 0:
		var scale_3d := BattleSpace.LOGIC_TO_3D_SCALE
		var center_3d := _game.soldier_pos
		var r: int = 1
		while r <= NineRings.RING_COUNT:
			if not NineRings.mask_contains_ring(_hovered_ring_mask, r):
				r += 1
				continue
			var start_r := r
			while r + 1 <= NineRings.RING_COUNT and NineRings.mask_contains_ring(_hovered_ring_mask, r + 1):
				r += 1
			var inner_m := NineRings.ring_inner_radius(start_r) * scale_3d
			var outer_m := NineRings.ring_visual_outer_radius(r) * scale_3d
			var fill_c := Color(
					0.28,
					0.82,
					1.0,
					0.14
			) if r <= 3 else (Color(1.0, 0.84, 0.30, 0.13) if r <= 6 else Color(0.95, 0.48, 0.35, 0.12))
			var line_c := Color(fill_c.r, fill_c.g, fill_c.b, 0.65)
			_draw_ground_ring_band(
					center_3d,
					Vector2(inner_m, outer_m),
					fill_c,
					line_c,
					maxf(1.2, s * 0.5)
			)
			r += 1


func _draw_colliders(s: float) -> void:
	if CombatTelemetry.show_colliders:
		for entry in _game.get_collider_entries():
			var pos3: Vector3 = entry["pos"]
			var r: float = entry["radius"]
			var is_player: bool = entry["is_player"]
			var col := COL_PLAYER_RING if is_player else COL_MONSTER_RING
			_draw_ground_ring(pos3, r, col, maxf(1.5, s * 0.6))


func _draw_health_bars(s: float) -> void:
	if not _game.soldier_dead:
		var sp := _view_3d.world_to_screen(
				_game.soldier_pos + Vector3(0.0, _game.get_player_hp_bar_height(), 0.0)
		)
		var bw := 16.0 * s
		var bh := 2.0 * s
		var bx := roundf(sp.x - bw * 0.5)
		var by := roundf(sp.y - bh * 0.5)
		var frac := clampf(_game.soldier_hp / maxf(_game.soldier_max_hp, 1.0), 0.0, 1.0)
		overlay.draw_rect(Rect2(bx - s, by - s, bw + 2.0 * s, bh + 2.0 * s), HP_FRAME)
		overlay.draw_rect(Rect2(bx, by, bw, bh), SOLDIER_HP_BG)
		var col := SOLDIER_HP_FILL if frac > 0.35 else SOLDIER_HP_LOW
		overlay.draw_rect(Rect2(bx, by, bw * frac, bh), col)

	for m in _game.get_hp_bar_entries():
		var hp: float = m["hp"]
		var mhp: float = m["max_hp"]
		if hp >= mhp - 0.01:
			continue
		var mp: Vector3 = m["pos"]
		var sp := _view_3d.world_to_screen(mp)
		var bw := 11.0 * s
		var bh := 1.5 * s
		var bx := roundf(sp.x - bw * 0.5)
		var by := roundf(sp.y)
		var frac := clampf(hp / maxf(mhp, 1.0), 0.0, 1.0)
		overlay.draw_rect(Rect2(bx - s * 0.5, by - s * 0.5, bw + s, bh + s), MOB_HP_FRAME)
		overlay.draw_rect(Rect2(bx, by, bw * frac, bh), MOB_HP_FILL)
