class_name BattleSim
extends Node3D

signal battle_logged(line: String, color: Color)
signal weather_visual_changed(visual: WeatherVisualPreset, immediate: bool)

const WorldPresenter := preload("res://windows/Battle/view_3d/battle_world_presenter.gd")

@export_group("Wave & Spawning")
## 怪物外圈刷出最小半径（米）
@export_range(10.0, 40.0, 0.5) var spawn_radius_min: float = 19.5
## 怪物外圈刷出最大半径（米）
@export_range(15.0, 45.0, 0.5) var spawn_radius_max: float = 23.5

var soldier_pos := Vector3.ZERO
var soldier_yaw: float = 0.0
var soldier_hp: float = 100.0
var soldier_max_hp: float = 100.0
var soldier_swing: float = 0.0
var soldier_flash: float = 0.0
var soldier_dead: bool = false

var kills: int = 0
var elapsed: float = 0.0

var muted: bool:
	get: return _presenter.muted

var damage_numbers: BattleDamageNumbers:
	get: return _presenter.damage_numbers

var perf_sim_ms: float = 0.0
var perf_batch_ms: float = 0.0

var _session: BattleSession
var _units_root: Node
var _map_item: MapItemData
var _observers: Array[RefCounted] = []
var _presenter := WorldPresenter.new()


func init_game(mat_unit: ShaderMaterial, height_fn: Callable = Callable()) -> void:
	_presenter.init(self, mat_unit, height_fn)

	_units_root = Node.new()
	_units_root.name = "BattleUnitsRoot"
	add_child(_units_root)

	_session = BattleSession.new()
	_session.name = "BattleSession"
	_session.units_root = _units_root
	_session.spawn_radius_min_logic = spawn_radius_min / BattleSpace.LOGIC_TO_3D_SCALE
	_session.spawn_radius_max_logic = spawn_radius_max / BattleSpace.LOGIC_TO_3D_SCALE
	_session.attach_observers = _attach_session_observers
	_session.build_run_modifiers = MapBoard.build_run_modifiers
	_session.loot_sink = Warehouse.add_item_instance
	_session.on_monster_seen = CollectionDB.mark_monster_seen
	_session.on_enemy_killed_hook = MapBoard.record_enemy_kill
	_session.battle_started.connect(_on_session_battle_started)
	add_child(_session)

	_presenter.reset_visuals(true)
	_reset_local_state(true)


func _exit_tree() -> void:
	_presenter.cleanup()


func get_battle_session() -> BattleSession:
	return _session


func is_paused() -> bool:
	return _session != null and _session.is_paused()


func start_session(map_item: MapItemData) -> void:
	_map_item = map_item
	if _session != null:
		_session.run_modifiers = MapBoard.build_run_modifiers()
	reset_run(false)


func stop_session() -> void:
	_observers.clear()
	_map_item = null
	if _session != null:
		_session.stop()
	_presenter.clear_fx()
	_reset_local_state(true)


func set_grass_audio_env(grass_enabled: bool, dirt_radius: float) -> void:
	_presenter.set_grass_audio_env(grass_enabled, dirt_radius)


func toggle_mute() -> void:
	_presenter.toggle_mute()


func play_ui_click() -> void:
	_presenter.play_ui_click()


func get_gpu_unit_count() -> int:
	return _presenter.get_gpu_unit_count()


func get_enemy_count() -> int:
	var battle := _active_battle()
	return battle.enemy_count() if battle != null else 0


func has_active_weather() -> bool:
	var battle := _active_battle()
	return battle != null and battle.weather != null


func get_weather_label() -> String:
	var battle := _active_battle()
	if battle != null and battle.weather != null:
		return battle.weather.get_hud_label()
	return ""


func get_weather_tooltip() -> String:
	var battle := _active_battle()
	if battle != null and battle.weather != null:
		return battle.weather.get_tooltip_text()
	return ""


func cycle_battle_weather() -> bool:
	if is_paused():
		return false
	var battle := _active_battle()
	if battle == null or not battle.is_running or battle.weather == null:
		return false
	var ids := WeatherCatalog.get_weather_ids()
	if ids.is_empty():
		return false
	var cur := battle.weather.active_id()
	var idx := ids.find(cur)
	var next_id := ids[(idx + 1) % ids.size()]
	return battle.weather.request_weather(next_id, 0.0, null, true)


func get_progress_label() -> String:
	if not _is_session_mode():
		return "IDLE"
	var phase := _session.get_map_phase()
	if phase == MapRun.Phase.BOSS_PHASE:
		var info := _session.get_boss_absorb_info()
		var bonus := int(info.get("hp_bonus_pct", 0))
		return "BOSS +%d%%" % bonus if bonus > 0 else "BOSS"
	if phase == MapRun.Phase.CLEARED:
		return "CLEARED"
	var progress := _session.get_map_progress()
	var cd := int(ceilf(_session.get_boss_countdown()))
	if progress.y > 0:
		return "BOSS %ds · %d/%d" % [cd, progress.x, progress.y]
	return "BOSS %ds" % cd


func get_boss_absorb_banner() -> String:
	if not _is_session_mode() or _session.get_map_phase() != MapRun.Phase.BOSS_PHASE:
		return ""
	var info := _session.get_boss_absorb_info()
	var mobs := int(info.get("mobs", 0))
	var elites := int(info.get("elites", 0))
	var bonus := int(info.get("hp_bonus_pct", 0))
	if mobs <= 0 and elites <= 0:
		return ""
	return "首领吞噬 小怪×%d 精英×%d · 生命+%d%%" % [mobs, elites, bonus]


func get_collider_entries() -> Array[Dictionary]:
	return _presenter.get_collider_entries(_active_battle())


func get_hp_bar_entries() -> Array[Dictionary]:
	return _presenter.get_hp_bar_entries(_active_battle())


func height_at(x: float, z: float) -> float:
	return _presenter.height_at(x, z)


func collect_trample_targets() -> Array[Vector4]:
	return _presenter.collect_trample_targets(_active_battle(), soldier_dead, soldier_pos)


func get_player_hp_bar_height() -> float:
	return _presenter.get_player_hp_bar_height()


func pick_enemy_at_ray(ray_origin: Vector3, ray_dir: Vector3) -> BattleUnit:
	return _presenter.pick_enemy_at_ray(_active_battle(), ray_origin, ray_dir)


func get_unit_pos_3d(unit: BattleUnit) -> Vector3:
	if unit == null or not is_instance_valid(unit):
		return Vector3.ZERO
	return _presenter.unit_pos_3d(unit)


func click_enemy(enemy: BattleUnit) -> bool:
	if is_paused():
		return false
	return UnitTriggerDispatcher.dispatch_enemy_clicked(_active_battle(), enemy)


func reset_run(silent: bool = false) -> void:
	_presenter.reset_visuals(silent)
	_reset_local_state(_map_item == null)

	if _map_item != null and _session != null:
		_session.spawn_radius_min_logic = spawn_radius_min / BattleSpace.LOGIC_TO_3D_SCALE
		_session.spawn_radius_max_logic = spawn_radius_max / BattleSpace.LOGIC_TO_3D_SCALE
		_session.start(_map_item, _build_loadout)
		_sync_soldier_from_session()
		return

	if _session != null:
		_session.stop()


func _reset_local_state(dead: bool) -> void:
	soldier_pos = Vector3(0.0, height_at(0.0, 0.0), 0.0)
	soldier_yaw = 0.0
	soldier_swing = 0.0
	soldier_flash = 0.0
	soldier_dead = dead
	if dead:
		soldier_hp = 0.0
	kills = 0
	elapsed = 0.0


func step_sim(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	var sim_paused := is_paused()
	if not sim_paused:
		elapsed += dt

	var battle := _active_battle()
	if battle != null:
		_sync_soldier_from_session()
		_presenter.step_unit_visuals(battle, dt, sim_paused)
		var p := battle.player
		if p != null and not p.is_dead:
			soldier_yaw = p.yaw
			soldier_swing = p.swing
			soldier_flash = p.flash

	var ts := Time.get_ticks_usec()
	perf_sim_ms = float(ts - t0) * 0.001
	_presenter.render_frame(battle, dt, sim_paused)
	perf_batch_ms = float(Time.get_ticks_usec() - ts) * 0.001


func _build_loadout() -> BattleLoadoutBuilder.Snapshot:
	return BattleLoadoutBuilder.from_grid(Equipment.vessel_grid(), Equipment.equipped_vessels())


func _on_session_battle_started(_battle: BattleManager) -> void:
	_sync_soldier_from_session()


func _attach_session_observers(battle: BattleManager) -> void:
	_presenter.clear_fx()
	_reset_local_state(false)
	_presenter.bind_loadout(_session.loadout)
	_observers.clear()
	_observers.append(CombatTelemetryAdapter.new(battle.events))
	_observers.append(CombatNarrator.new(battle))
	_observers.append(BattleLogAdapter.new(battle.events, _on_session_log_line))
	_observers.append(
			_presenter.create_bridge(battle, _on_session_enemy_killed, _on_session_weather_changed)
	)


func _on_session_weather_changed(visual: WeatherVisualPreset, is_initial: bool) -> void:
	weather_visual_changed.emit(visual, is_initial)


func _on_session_log_line(text: String, color: Color) -> void:
	battle_logged.emit(text, color)


func _on_session_enemy_killed() -> void:
	kills += 1


func _is_session_mode() -> bool:
	return (
			_map_item != null
			and _session != null
			and _session.session_state != BattleSession.SessionState.STOPPED
	)


func _active_battle() -> BattleManager:
	return _session.battle if _is_session_mode() else null


func _sync_soldier_from_session() -> void:
	var battle := _active_battle()
	if battle == null or battle.player == null:
		soldier_dead = true
		return
	var p := battle.player
	soldier_pos = _presenter.logic_to_3d(p.position)
	soldier_dead = p.is_dead
	if p.health_attr != null:
		soldier_hp = p.health_attr.current_value
	if p.max_health_attr != null:
		soldier_max_hp = maxf(p.max_health_attr.current_value, 1.0)
