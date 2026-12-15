class_name MapRun
extends RefCounted

enum Phase {
	MOB_PHASE,
	BOSS_PHASE,
	CLEARED,
}

var map_data: MapData
var modifiers: MapRunModifiers
var _phase: Phase = Phase.MOB_PHASE
var _elapsed_seconds: float = 0.0
var _mob_spawned: int = 0
var _mob_killed: int = 0
var _mob_timer: float = 0.0
var _elite_kill_progress: int = 0
var _elite_spawned: int = 0
var _boss_spawned: bool = false
var _boss_killed: bool = false


func _init(p_map_data: MapData, p_modifiers: MapRunModifiers = null) -> void:
	map_data = p_map_data
	modifiers = p_modifiers if p_modifiers != null else MapRunModifiers.new()
	if map_data == null:
		_phase = Phase.CLEARED


func effective_mob_total() -> int:
	if map_data == null:
		return 0
	return modifiers.effective_mob_total(map_data.mob_total)


func effective_mob_interval() -> float:
	if map_data == null:
		return 0.0
	var base_interval := modifiers.effective_mob_interval(map_data.mob_interval_seconds)
	var mob_total := effective_mob_total()
	var window := maxf(NineRings.mob_spawn_window_seconds, 1.0)
	if mob_total <= 1:
		return base_interval
	var fit_interval := window / float(mob_total)
	if base_interval <= 0.0:
		return fit_interval
	return minf(base_interval, fit_interval)


func effective_elite_threshold() -> int:
	if map_data == null:
		return 0
	return modifiers.effective_elite_threshold(map_data.elite_every_mob_kills)


func phase() -> Phase:
	return _phase


func elapsed_seconds() -> float:
	return _elapsed_seconds


func boss_countdown_seconds() -> float:
	if _phase != Phase.MOB_PHASE:
		return 0.0
	return maxf(0.0, NineRings.boss_spawn_seconds - _elapsed_seconds)


func take_initial_spawns(rng: RandomNumberGenerator = null) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	var mob_total := effective_mob_total()
	if map_data == null or _mob_spawned >= mob_total:
		return due
	var req := _pick_from_pool(map_data.mob_pool, rng)
	if not req.is_empty():
		_mob_spawned += 1
		due.append(req)
	return due


func advance(
		delta: float,
		rng: RandomNumberGenerator = null,
		alive_non_boss_enemies: int = -1
) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	if map_data == null or _phase != Phase.MOB_PHASE:
		return due

	_elapsed_seconds += maxf(delta, 0.0)
	var mob_total := effective_mob_total()
	_spawn_timed_mobs(due, mob_total, rng, delta)

	_spawn_remaining_mobs(due, mob_total, rng)

	var time_reached := _elapsed_seconds >= NineRings.boss_spawn_seconds
	var cleared_early := (
			_mob_spawned >= mob_total
			and alive_non_boss_enemies == 0
			and due.is_empty()
	)
	if time_reached or cleared_early:
		var boss_reqs := _trigger_boss_phase(rng, time_reached)
		due.append_array(boss_reqs)

	return due


func _spawn_timed_mobs(
		due: Array[Dictionary],
		mob_total: int,
		rng: RandomNumberGenerator,
		delta: float
) -> void:
	var interval := effective_mob_interval()
	var mob_window := NineRings.mob_spawn_window_seconds

	if interval > 0.0 and _mob_spawned < mob_total and _elapsed_seconds <= mob_window:
		_mob_timer += delta
		while _mob_timer >= interval and _mob_spawned < mob_total:
			_mob_timer -= interval
			var req := _pick_from_pool(map_data.mob_pool, rng)
			if req.is_empty():
				break
			_mob_spawned += 1
			due.append(req)


func _spawn_remaining_mobs(
		due: Array[Dictionary],
		mob_total: int,
		rng: RandomNumberGenerator
) -> void:
	if _elapsed_seconds >= NineRings.mob_spawn_window_seconds and _mob_spawned < mob_total:
		while _mob_spawned < mob_total:
			var req := _pick_from_pool(map_data.mob_pool, rng)
			if req.is_empty():
				break
			_mob_spawned += 1
			due.append(req)


func on_monster_killed(
		_monster_id: StringName,
		tier: int = MonsterData.Tier.MOB,
		rng: RandomNumberGenerator = null
) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	if map_data == null:
		return due
	var mob_total := effective_mob_total()
	var elite_threshold := effective_elite_threshold()
	if tier == MonsterData.Tier.MOB:
		_mob_killed += 1
		_spawn_elites(due, elite_threshold, rng)
		if _phase == Phase.MOB_PHASE and _mob_killed >= mob_total:
			due.append_array(_trigger_boss_phase(rng, true))
	elif tier == MonsterData.Tier.BOSS:
		_boss_killed = true
		_phase = Phase.CLEARED
	return due


func _spawn_elites(
		due: Array[Dictionary],
		elite_threshold: int,
		rng: RandomNumberGenerator
) -> void:
	if _phase == Phase.MOB_PHASE and elite_threshold > 0 and not map_data.elite_pool.is_empty():
		_elite_kill_progress += 1
		while _elite_kill_progress >= elite_threshold:
			_elite_kill_progress -= elite_threshold
			var elite_req := _pick_from_pool(map_data.elite_pool, rng)
			if not elite_req.is_empty():
				_elite_spawned += 1
				due.append(elite_req)


func _trigger_boss_phase(rng: RandomNumberGenerator, absorb_remaining: bool) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	if _boss_spawned:
		return due
	if map_data.boss_entry != null:
		_boss_spawned = true
		_phase = Phase.BOSS_PHASE
		due.append({
			"monster_id": map_data.boss_entry.monster_id,
			"level": map_data.boss_entry.roll_level(rng),
			"is_boss": true,
			"absorb_remaining": absorb_remaining,
		})
	else:
		_phase = Phase.CLEARED
	return due


func is_finished() -> bool:
	if map_data == null:
		return true
	if _phase == Phase.CLEARED:
		return true
	if map_data.boss_entry != null:
		return _boss_killed
	return _mob_spawned >= effective_mob_total() and _mob_killed >= effective_mob_total()


func progress() -> Vector2i:
	if map_data == null:
		return Vector2i.ZERO
	return Vector2i(_mob_spawned, effective_mob_total())


func state() -> Dictionary:
	if map_data == null:
		return {}
	return {
		"map_id": String(map_data.content_id),
		"phase": Phase.keys()[_phase],
		"elapsed_seconds": _elapsed_seconds,
		"boss_countdown": boss_countdown_seconds(),
		"level_range": [map_data.level_range.x, map_data.level_range.y],
		"mob_spawned": _mob_spawned,
		"mob_killed": _mob_killed,
		"mob_total": effective_mob_total(),
		"elite_every_mob_kills": effective_elite_threshold(),
		"elite_spawned": _elite_spawned,
		"boss_spawned": _boss_spawned,
		"boss_killed": _boss_killed,
	}


func _pick_from_pool(
		pool: Array[MapSpawnPoolEntry],
		rng: RandomNumberGenerator
) -> Dictionary:
	var total_weight := _pool_weight(pool)
	if total_weight <= 0.0:
		return {}
	var roll := rng.randf() * total_weight if rng != null else 0.0
	var acc: float = 0.0
	var chosen: MapSpawnPoolEntry = null
	for entry in pool:
		if entry == null or entry.monster_id.is_empty() or entry.weight <= 0.0:
			continue
		acc += entry.weight
		chosen = entry
		if roll <= acc:
			break
	if chosen == null:
		return {}
	return {
		"monster_id": chosen.monster_id,
		"level": chosen.roll_level(rng),
	}


func _pool_weight(pool: Array[MapSpawnPoolEntry]) -> float:
	var total_weight: float = 0.0
	for entry in pool:
		if entry != null and not entry.monster_id.is_empty() and entry.weight > 0.0:
			total_weight += entry.weight
	return total_weight
