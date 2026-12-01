class_name BattleHud
extends Control

const HP_FRAME := Color(0.04, 0.04, 0.06, 0.88)
const SOLDIER_HP_BG := Color(0.16, 0.14, 0.12, 0.92)
const SOLDIER_HP_FILL := Color(0.32, 0.86, 0.96)
const SOLDIER_HP_LOW := Color(0.96, 0.34, 0.24)
const MOB_HP_FRAME := Color(0.04, 0.04, 0.06, 0.82)
const MOB_HP_FILL := Color(0.95, 0.42, 0.24)
const COL_PLAYER_RING := Color(0.10, 0.72, 1.0, 0.95)
const COL_MONSTER_RING := Color(1.0, 0.86, 0.24, 0.90)
const COL_RING_SEGS := 20

var _main: BattleArena
var _game: BattleSim
var _view_3d: BattleView3D

var ui_s: int = 3
var show_perf: bool = false
var _perf_acc_t: float = 0.25
var _perf_sim_avg: float = 0.0
var _perf_batch_avg: float = 0.0

var _ic_pause: Texture2D
var _ic_play: Texture2D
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
var _last_show_perf: int = -1
var _last_banner: String = ""
var _overlay_dirty: bool = true

@onready var overlay: Control = %WorldOverlay
@onready var hud_root: Control = %HudRoot
@onready var wave_lbl: Label = %WaveLabel
@onready var kills_lbl: Label = %KillsLabel
@onready var hp_lbl: Label = %HpLabel
@onready var mobs_lbl: Label = %MobsLabel
@onready var pause_btn: Button = %PauseBtn
@onready var mute_btn: Button = %MuteBtn
@onready var dof_btn: Button = %DofBtn
@onready var weather_btn: Button = %WeatherBtn
@onready var perf_btn: Button = %PerfBtn
@onready var reset_btn: Button = %ResetBtn
@onready var perf_plate: PanelContainer = %PerfPlate
@onready var perf_line1: Label = %PerfLine1
@onready var perf_line2: Label = %PerfLine2
@onready var banner_lbl: Label = %BannerLabel


func init_ui(main_ref: BattleArena, game_ref: BattleSim, view_ref: BattleView3D) -> void:
	_main = main_ref
	_game = game_ref
	_view_3d = view_ref

	var fnt := load("res://windows/Battle/assets/fonts/pixel9.fnt")
	if fnt is FontFile:
		var ff := fnt as FontFile
		ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		ff.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY

	_ic_pause = load("res://windows/Battle/assets/icons/pause.png")
	_ic_play = load("res://windows/Battle/assets/icons/play.png")
	_ic_sound = load("res://windows/Battle/assets/icons/sound.png")
	_ic_mute = load("res://windows/Battle/assets/icons/mute.png")

	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	overlay.draw.connect(_on_overlay_draw)
	pause_btn.pressed.connect(func(): _main.toggle_pause())
	mute_btn.pressed.connect(func(): _main.toggle_mute())
	dof_btn.pressed.connect(func(): _main.toggle_dof())
	weather_btn.pressed.connect(func(): _main.toggle_weather())
	perf_btn.pressed.connect(func(): _main.toggle_perf_overlay())
	reset_btn.pressed.connect(func(): _main.reset_run())
	perf_plate.visible = false
	banner_lbl.visible = false

	_sync_hud_layout()
	resized.connect(_sync_hud_layout)


func _sync_hud_layout() -> void:
	var win_sz := size
	ui_s = maxi(2, int(roundf(win_sz.y / 430.0)))
	var lw := win_sz.x / float(ui_s)
	var lh := win_sz.y / float(ui_s)
	hud_root.scale = Vector2(ui_s, ui_s)
	hud_root.size = Vector2(lw, lh)
	_overlay_dirty = true


func toggle_perf_overlay() -> void:
	show_perf = not show_perf
	perf_plate.visible = show_perf
	_perf_acc_t = 0.25


func update_perf_overlay(dt: float, fps: int, mons_n: int, kills_n: int, gpu_units: int, sim_ms: float, batch_ms: float, vp_sz: Vector2i) -> void:
	if not show_perf:
		return
	_perf_sim_avg = lerpf(_perf_sim_avg, sim_ms, 0.25)
	_perf_batch_avg = lerpf(_perf_batch_avg, batch_ms, 0.25)
	_perf_acc_t += dt
	if _perf_acc_t < 0.22:
		return
	_perf_acc_t = 0.0
	perf_line1.text = "FPS %d · Mons %d · Kills %d · Units %d" % [fps, mons_n, kills_n, gpu_units]
	perf_line2.text = "CPU Sim %.1fms · Batch %.1fms · VP %dx%d" % [_perf_sim_avg, _perf_batch_avg, vp_sz.x, vp_sz.y]


func update_ui(_dt: float) -> void:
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

	var paused_i := 1 if _main.paused else 0
	if paused_i != _last_paused:
		_last_paused = paused_i
		pause_btn.icon = _ic_play if _main.paused else _ic_pause
		_overlay_dirty = true

	var muted_i := 1 if _game.muted else 0
	if muted_i != _last_muted:
		_last_muted = muted_i
		mute_btn.icon = _ic_mute if _game.muted else _ic_sound

	var dof_i := 1 if _main.is_dof_enabled() else 0
	if dof_i != _last_dof:
		_last_dof = dof_i
		dof_btn.text = "DOF:ON" if _main.is_dof_enabled() else "DOF:OFF"

	var weather_text := _main.get_weather_label()
	if weather_text != _last_weather:
		_last_weather = weather_text
		weather_btn.text = weather_text

	var perf_i := 1 if show_perf else 0
	if perf_i != _last_show_perf:
		_last_show_perf = perf_i
		perf_btn.text = "PERF*" if show_perf else "PERF"

	var banner := ""
	if _game.soldier_dead:
		banner = "SOLDIER FALLEN · RESPAWNING %.1fs" % maxf(0.0, _game.soldier_respawn_t)
	elif _game.map_clear_restart_t > 0.0:
		banner = "MAP CLEARED · RESTARTING %.1fs" % maxf(0.0, _game.map_clear_restart_t)
	elif _main.paused:
		banner = "PAUSED"
	if banner != _last_banner:
		_last_banner = banner
		banner_lbl.visible = not banner.is_empty()
		if not banner.is_empty():
			banner_lbl.text = banner

	if not _main.paused or _overlay_dirty:
		_overlay_dirty = false
		overlay.queue_redraw()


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


func _on_overlay_draw() -> void:
	if _game == null or _view_3d == null:
		return
	var s := float(ui_s)

	if CombatTelemetry.show_colliders:
		for entry in _game.get_collider_entries():
			var pos3: Vector3 = entry["pos"]
			var r: float = entry["radius"]
			var is_player: bool = entry["is_player"]
			var col := COL_PLAYER_RING if is_player else COL_MONSTER_RING
			_draw_ground_ring(pos3, r, col, maxf(1.5, s * 0.6))

	if not _game.soldier_dead:
		var sp := _view_3d.world_to_screen(_game.soldier_pos + Vector3(0.0, _game.get_player_hp_bar_height(), 0.0))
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

	if CombatTelemetry.show_damage_numbers and _game.damage_numbers != null:
		_game.damage_numbers.draw(overlay, _view_3d.world_to_screen, s)
