class_name WorkbenchSandbox
extends RefCounted

const FALLBACK_TARGET_A: MonsterData = preload("res://base_mods/core/monsters/green_slime/green_slime_monster.tres")
const FALLBACK_TARGET_B: MonsterData = preload("res://base_mods/core/monsters/blue_slime/blue_slime_monster.tres")
const FALLBACK_TARGET_BOSS: MonsterData = preload("res://base_mods/core/monsters/slime_king/slime_king_monster.tres")

var _host: Node
var _view: BattleView3D
var _sandbox_root: Node3D
var _battle: BattleManager
var _presenter: BattleWorldPresenter
var _bridge: Battle3DBridge
var _active: bool = false
var _elapsed: float = 0.0
var _tick_accum: float = 0.0
var _kills: int = 0
var _total_dmg: float = 0.0
var _monster: MonsterData
var _subject_units: Array[BattleUnit] = []


func is_active() -> bool:
	return _active


func start(host: Node, view: BattleView3D, monster: MonsterData, count: int = 1) -> void:
	stop()
	if host == null or view == null or monster == null:
		return
	_host = host
	_view = view
	_monster = monster
	_elapsed = 0.0
	_tick_accum = 0.0
	_kills = 0
	_total_dmg = 0.0
	_subject_units.clear()

	_battle = BattleManager.new()
	_battle.name = "StudioSandboxBattle"
	_host.add_child(_battle)
	_battle.setup()
	_battle.clock.manual = true

	_sandbox_root = Node3D.new()
	_sandbox_root.name = "StudioSandboxRoot"
	_view.get_world_root().add_child(_sandbox_root)

	_presenter = BattleWorldPresenter.new()
	_presenter.init(_sandbox_root, _view.get_unit_material(), _view.height_at)
	_bridge = _presenter.create_bridge(_battle, _on_enemy_killed)

	var player := BattleUnit.create_headless(BattleUnit.Team.PLAYER)
	player.name = "SandboxPlayerAnchor"
	player.unit_name = "主角木桩"
	player.max_health = 99999.0
	player.position = Vector2.ZERO
	player.body_radius = 6.0
	_battle.add_child(player)
	player.setup_from_scene(_battle)
	_battle.player = player
	_battle.add_unit(player)

	var spawn_count := clampi(count, 1, 8)
	if monster.unit_kind == MonsterData.UnitKind.FRIEND:
		_spawn_friend_trial(monster, spawn_count)
	else:
		_watch_target_damage(player)
		_spawn_enemy_trial(monster, spawn_count)

	_battle.begin()
	_active = true


func stop() -> void:
	_active = false
	_bridge = null
	_subject_units.clear()
	if _presenter != null:
		_presenter.clear_fx()
		_presenter.cleanup()
		_presenter = null
	if _sandbox_root != null and is_instance_valid(_sandbox_root):
		if _sandbox_root.get_parent() != null:
			_sandbox_root.get_parent().remove_child(_sandbox_root)
		_sandbox_root.free()
	_sandbox_root = null
	if _battle != null and is_instance_valid(_battle):
		_battle.is_running = false
		if _battle.get_parent() != null:
			_battle.get_parent().remove_child(_battle)
		_battle.free()
	_battle = null


func step(delta: float, time_scale: float = 1.0, view_h: float = BattleView3D.BASE_VIEW_H) -> void:
	if not _active or _battle == null or _presenter == null or _view == null:
		return
	var dt := minf(delta, 0.05) * clampf(time_scale, 0.1, 2.0)
	_elapsed += dt
	var tick_dt := _battle.clock.tick_seconds if _battle.clock != null else (1.0 / 60.0)
	_tick_accum += dt
	var steps: int = 0
	while _tick_accum >= tick_dt and steps < 8:
		_tick_accum -= tick_dt
		steps += 1
		if _battle.clock != null:
			_battle.clock.advance(tick_dt)
		_battle.advance_units(tick_dt)
		_battle.advance_projectiles(tick_dt)
		_battle.advance(tick_dt)
	_presenter.step_unit_visuals(_battle, dt, false)
	_presenter.render_frame(_battle, dt)
	_view.step_visuals(dt, false)
	_view._rig.update_ortho_camera(view_h, Vector3(0.0, 0.45, 0.0))
	_view._rig.sync_frame_uniforms()


func get_summary() -> String:
	if not _active or _battle == null:
		return ""
	var dps := _total_dmg / maxf(_elapsed, 0.1)
	var kind_str := (
			"伙伴试跑"
			if (_monster != null and _monster.unit_kind == MonsterData.UnitKind.FRIEND)
			else "敌怪试跑"
	)
	var cast_counts := _collect_cast_counts()
	var acts := int(cast_counts[0])
	var rels := int(cast_counts[1])
	var cast_str := "%d" % acts if rels <= acts else "%d(释放%d)" % [acts, rels]
	var base_str := "[%s] %.1fs · 存活敌 %d · 施法 %s · 击杀 %d · 总伤 %.0f (%.1f/s)" % [
		kind_str,
		_elapsed,
		_battle.enemy_count(),
		cast_str,
		_kills,
		_total_dmg,
		dps,
	]
	if acts > 0 and _total_dmg <= 0.01:
		var diag := _collect_empty_diag()
		if not diag.is_empty():
			base_str += " · ⚠ %s" % diag
	return base_str


func _spawn_enemy_trial(monster: MonsterData, count: int) -> void:
	for i in range(count):
		var angle := TAU * float(i) / float(maxi(count, 1))
		var pos := Vector2(cos(angle), sin(angle)) * 88.0
		var unit := _spawn_monster_unit(monster, BattleUnit.Team.ENEMY, pos, 1.0)
		_subject_units.append(unit)


func _spawn_friend_trial(monster: MonsterData, count: int) -> void:
	for i in range(count):
		var ofs := Vector2(-24.0 - float(i) * 14.0, (float(i % 2) * 2.0 - 1.0) * 16.0)
		var unit := _spawn_monster_unit(monster, BattleUnit.Team.PLAYER, ofs, 1.0)
		_subject_units.append(unit)
	var dummy_specs: Array[Array] = [
		[FALLBACK_TARGET_A, Vector2(68.0, -24.0), 1.0],
		[FALLBACK_TARGET_B, Vector2(82.0, 28.0), 0.35],
		[FALLBACK_TARGET_BOSS, Vector2(105.0, 4.0), 1.0],
	]
	for spec in dummy_specs:
		var md := spec[0] as MonsterData
		if md == null:
			continue
		var pos: Vector2 = spec[1]
		var hp_ratio: float = float(spec[2])
		var dummy := _spawn_monster_unit(md, BattleUnit.Team.ENEMY, pos, hp_ratio, false)
		dummy.move_speed = 0.0
		_watch_target_damage(dummy)


func _spawn_monster_unit(
		data: MonsterData,
		team: BattleUnit.Team,
		pos: Vector2,
		hp_ratio: float,
		grant_souls: bool = true
) -> BattleUnit:
	var unit := BattleUnit.create_headless(team)
	unit.name = "Sandbox_%s_%d" % [String(data.content_id), randi() % 9999]
	unit.unit_name = (
			data.display_name
			if not data.display_name.is_empty()
			else String(data.content_id)
	)
	unit.is_friend = team == BattleUnit.Team.PLAYER
	unit.level = 1
	unit.tier = data.tier
	unit.max_health = maxf(data.max_health_for_level(1), 1.0)
	unit.move_speed = data.move_speed
	unit.position = pos
	unit.cache_monster_visuals(data)
	if grant_souls:
		unit.souls = data.soul_list()
		unit.engage_ring = unit.compute_soul_engage_ring()
	_battle.add_child(unit)
	unit.setup_from_scene(_battle)
	if grant_souls and not unit.souls.is_empty():
		unit.ensure_soul_abilities_loaded()
	if hp_ratio < 0.999 and unit.health_attr != null:
		var target_hp := maxf(1.0, floorf(unit.max_health * hp_ratio))
		unit.health_attr.base_value = target_hp
		unit.health_attr.current_value = target_hp
	_battle.add_unit(unit)
	return unit


func _watch_target_damage(target: BattleUnit) -> void:
	if target == null or target.asc == null:
		return
	target.asc.attribute_changed.connect(_on_target_attribute_changed)


func _on_target_attribute_changed(
		attribute_name: String,
		old_value: float,
		new_value: float,
		_spec: CombatEffectSpec
) -> void:
	if attribute_name == "health" and new_value < old_value:
		_total_dmg += old_value - new_value


func _collect_cast_counts() -> Array[int]:
	var acts: int = 0
	var rels: int = 0
	for unit in _subject_units:
		if unit == null or not is_instance_valid(unit):
			continue
		for runtime in unit.loadout:
			if runtime == null:
				continue
			acts += int(runtime.counter("activations"))
			rels += int(runtime.counter("releases"))
	return [acts, rels]


func _collect_empty_diag() -> String:
	var reasons := _empty_cast_reasons()
	var dist_str := _subject_distance_text()
	if reasons.is_empty():
		return dist_str
	return "%s (%s)" % ["、".join(reasons), dist_str] if not dist_str.is_empty() else "、".join(reasons)


func _empty_cast_reasons() -> Array[String]:
	var reasons: Array[String] = []
	for unit in _subject_units:
		if unit == null or not is_instance_valid(unit):
			continue
		for runtime in unit.loadout:
			if runtime == null or runtime.ability == null:
				continue
			var auto := runtime.ability as AutoCastAbility
			if auto == null:
				continue
			for r in auto._last_empty_reasons:
				if not reasons.has(r):
					reasons.append(r)
	return reasons


func _subject_distance_text() -> String:
	var dist_str := ""
	if not _subject_units.is_empty() and _battle != null and _battle.player != null:
		var u := _subject_units[0]
		if u != null and is_instance_valid(u):
			dist_str = "距%.1f/接敌%.1f" % [u.distance_to_unit(_battle.player), u.engage_distance_to(_battle.player)]
	return dist_str


func _on_enemy_killed(_unit: BattleUnit) -> void:
	_kills += 1
