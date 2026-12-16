class_name BattleArena
extends Control

signal battle_logged(line: String, color: Color)

var paused: bool = false
var _preview_weather_id: StringName = WeatherCatalog.CLEAR_WEATHER_ID

@onready var view_3d: BattleView3D = %BattleView3D
@onready var game: BattleSim = %BattleSim
@onready var ui: BattleHud = %BattleHud


func _ready() -> void:
	view_3d.initialize()
	game.battle_logged.connect(func(line: String, color: Color) -> void:
		battle_logged.emit(line, color))
	game.weather_visual_changed.connect(func(visual: WeatherVisualPreset, immediate: bool) -> void:
		view_3d.set_weather_visual(visual, immediate)
	)
	game.init_game(view_3d.get_unit_material(), view_3d.height_at)
	game.set_grass_audio_env(view_3d.is_grass_enabled(), view_3d.get_dirt_clearing_radius())
	ui.init_ui(game, view_3d)
	ui.toggle_pause_requested.connect(toggle_pause)
	ui.toggle_mute_requested.connect(toggle_mute)
	ui.toggle_dof_requested.connect(toggle_dof)
	ui.toggle_weather_requested.connect(toggle_weather)
	ui.toggle_perf_overlay_requested.connect(toggle_perf_overlay)
	ui.reset_run_requested.connect(reset_run)


func _process(delta: float) -> void:
	var active := is_visible_in_tree()
	view_3d.sync_active(active)
	if not active:
		return

	var rdt := minf(delta, 0.05)
	game.set_paused(paused)
	if not paused:
		game.step_sim(rdt)

	view_3d.set_trample_targets(game.collect_trample_targets())
	view_3d.step_visuals(rdt, paused)

	ui.update_ui(rdt, paused, is_dof_enabled(), get_weather_label(), get_weather_tooltip())
	ui.update_perf_overlay(rdt)


func get_weather_label() -> String:
	if game != null and game.has_active_weather():
		return game.get_weather_label()
	var def := WeatherCatalog.get_weather(_preview_weather_id)
	if def == null:
		def = WeatherCatalog.default_weather()
	return def.short_label


func get_weather_tooltip() -> String:
	if game != null and game.has_active_weather():
		return game.get_weather_tooltip()
	var def := WeatherCatalog.get_weather(_preview_weather_id)
	if def == null:
		def = WeatherCatalog.default_weather()
	return "%s\n%s" % [
		def.display_name,
		def.description,
	] if not def.description.is_empty() else def.display_name


func is_dof_enabled() -> bool:
	return view_3d.dof_enabled


func toggle_pause() -> void:
	paused = not paused
	game.set_paused(paused)
	game.play_ui_click()


func toggle_mute() -> void:
	game.toggle_mute()


func toggle_dof() -> void:
	view_3d.toggle_dof()
	game.play_ui_click()


func toggle_weather() -> void:
	if game != null and game.has_active_weather():
		game.cycle_battle_weather()
		game.play_ui_click()
		return
	var ids := WeatherCatalog.get_weather_ids()
	if not ids.is_empty():
		var idx := ids.find(_preview_weather_id)
		var next_id := ids[(idx + 1) % ids.size()]
		set_weather_id(next_id, false)
	game.play_ui_click()


func toggle_perf_overlay() -> void:
	ui.toggle_perf_overlay()
	game.play_ui_click()


func get_battle_session() -> BattleSession:
	return game.get_battle_session() if game != null else null


func start_run(map_item: MapItemData = null, soul_slots: Array[SoulSlot] = []) -> void:
	paused = false
	game.set_paused(false)
	game.start_session(map_item, soul_slots)


func stop_run() -> void:
	paused = true
	game.stop_session()


func set_weather_id(weather_id: StringName, immediate: bool = true) -> void:
	var target_id := weather_id if weather_id != &"" else WeatherCatalog.CLEAR_WEATHER_ID
	var def := WeatherCatalog.get_weather(target_id)
	if def == null:
		def = WeatherCatalog.default_weather()
		target_id = def.content_id
	_preview_weather_id = target_id
	view_3d.set_weather_visual(def.visual_preset, immediate)


func apply_map_visuals(map_data: MapData) -> void:
	var stage := map_data.stage_preset if map_data != null else null
	view_3d.load_stage(stage)
	var weather_id := WeatherCatalog.resolve_map_weather_id(map_data, MapBoard.build_run_modifiers())
	set_weather_id(weather_id, true)
	game.set_grass_audio_env(view_3d.is_grass_enabled(), view_3d.get_dirt_clearing_radius())


func reset_run() -> void:
	game.reset_run()
	game.play_ui_click()
