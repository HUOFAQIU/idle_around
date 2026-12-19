class_name BattleArena
extends Control

signal battle_logged(line: String, color: Color)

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
	ui.toggle_weather_requested.connect(toggle_weather)
	ui.reset_run_requested.connect(reset_run)
	ui.resume_battle_requested.connect(resume_run)
	view_3d.gui_input.connect(_on_view_3d_gui_input)
	_connect_inventory_signals()


func _process(delta: float) -> void:
	var session := get_battle_session()
	if session != null:
		session.poll_auto_resume()

	var active := is_visible_in_tree()
	view_3d.sync_active(active)
	if not active:
		return

	var rdt := minf(delta, 0.05)
	var sim_paused := is_battle_paused()
	game.step_sim(rdt)

	view_3d.set_trample_targets(game.collect_trample_targets())
	view_3d.step_visuals(rdt, sim_paused)
	_update_hover_enemy(sim_paused)

	ui.update_ui(rdt, sim_paused, get_weather_label(), get_weather_tooltip())


func _exit_tree() -> void:
	_disconnect_inventory_signals()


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


func is_battle_paused() -> bool:
	var session := get_battle_session()
	return session != null and session.is_paused()


func _connect_inventory_signals() -> void:
	if Inventory == null:
		return
	if not Inventory.adjustment_started.is_connected(_on_equipment_adjustment_started):
		Inventory.adjustment_started.connect(_on_equipment_adjustment_started)
	if not Inventory.adjustment_finished.is_connected(_on_equipment_adjustment_finished):
		Inventory.adjustment_finished.connect(_on_equipment_adjustment_finished)
	if not Inventory.drag_controller.placed.is_connected(_on_drag_placed):
		Inventory.drag_controller.placed.connect(_on_drag_placed)


func _disconnect_inventory_signals() -> void:
	if Inventory == null:
		return
	if Inventory.adjustment_started.is_connected(_on_equipment_adjustment_started):
		Inventory.adjustment_started.disconnect(_on_equipment_adjustment_started)
	if Inventory.adjustment_finished.is_connected(_on_equipment_adjustment_finished):
		Inventory.adjustment_finished.disconnect(_on_equipment_adjustment_finished)
	if Inventory.drag_controller.placed.is_connected(_on_drag_placed):
		Inventory.drag_controller.placed.disconnect(_on_drag_placed)


func _on_equipment_adjustment_started() -> void:
	var session := get_battle_session()
	if session != null:
		session.on_equipment_adjustment_started()


func _on_equipment_adjustment_finished(quick: bool) -> void:
	var session := get_battle_session()
	if session != null and (quick or session.is_adjusting()):
		session.on_equipment_adjustment_finished()


func _on_drag_placed(target: ContainerData, _item: ItemData) -> void:
	var session := get_battle_session()
	if session == null or session.session_state == BattleSession.SessionState.STOPPED:
		return
	if Equipment.is_combat_container(target) and not session.is_adjusting():
		session.on_equipment_adjustment_started()


func toggle_weather() -> void:
	if is_battle_paused():
		return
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


func get_battle_session() -> BattleSession:
	return game.get_battle_session() if game != null else null


func start_run(map_item: MapItemData = null) -> void:
	game.start_session(map_item)


func stop_run() -> void:
	view_3d.clear_hovered_enemy()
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
	var session := get_battle_session()
	if (
			session == null
			or session.session_state == BattleSession.SessionState.STOPPED
			or session.is_adjusting()
	):
		return
	game.reset_run()
	view_3d.clear_hovered_enemy()
	game.play_ui_click()


func _can_interact_arena(sim_paused: bool) -> bool:
	if sim_paused or game == null or view_3d == null or game.get_enemy_count() <= 0:
		return false
	if Inventory != null and Inventory.drag_controller != null:
		if Inventory.drag_controller.is_dragging():
			return false
	return true


func _pick_enemy_at_local_pos(local_pos: Vector2) -> BattleUnit:
	if not Rect2(Vector2.ZERO, view_3d.size).has_point(local_pos):
		return null
	var ray := view_3d.screen_to_ray(local_pos)
	if ray.is_empty():
		return null
	return game.pick_enemy_at_ray(ray["origin"] as Vector3, ray["dir"] as Vector3)


func _update_hover_enemy(sim_paused: bool) -> void:
	if not _can_interact_arena(sim_paused):
		view_3d.clear_hovered_enemy()
		return
	var vp := get_viewport()
	if vp == null or vp.gui_get_hovered_control() != view_3d:
		view_3d.clear_hovered_enemy()
		return
	var enemy := _pick_enemy_at_local_pos(view_3d.get_local_mouse_position())
	if enemy == null:
		view_3d.clear_hovered_enemy()
		return
	view_3d.set_hovered_enemy(enemy, game.get_unit_pos_3d(enemy))


func _on_view_3d_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not _can_interact_arena(is_battle_paused()):
		return
	var enemy := _pick_enemy_at_local_pos(mb.position)
	if enemy == null:
		view_3d.clear_hovered_enemy()
		return
	view_3d.set_hovered_enemy(enemy, game.get_unit_pos_3d(enemy))
	game.click_enemy(enemy)


func resume_run() -> void:
	var session := get_battle_session()
	if session != null and session.resume_from_countdown():
		game.play_ui_click()
