class_name BattleWeatherSystem
extends RefCounted

const MAX_TRANSITION_DEPTH: int = 4

var _battle: BattleManager
var _base_weather_id: StringName = WeatherCatalog.CLEAR_WEATHER_ID
var _active_weather_id: StringName = WeatherCatalog.CLEAR_WEATHER_ID
var _active_def: WeatherDef
var _override_active: bool = false
var _remaining_seconds: float = 0.0
var _max_duration: float = 0.0
var _source_unit: BattleUnit
var _source_team: int = -1
var _source_runtime: SoulRuntime
var _tick_elapsed: float = 0.0
var _tracked_effects: Array[Dictionary] = []
var _local_weathers: Dictionary = {}
var _transition_depth: int = 0
var _started: bool = false


func setup(battle: BattleManager, base_weather_id: StringName = &"") -> void:
	_battle = battle
	_base_weather_id = base_weather_id if base_weather_id != &"" else WeatherCatalog.CLEAR_WEATHER_ID
	_active_weather_id = _base_weather_id
	_active_def = resolve_weather(_active_weather_id)
	if _active_def == null:
		_active_weather_id = WeatherCatalog.CLEAR_WEATHER_ID
		_active_def = WeatherCatalog.default_weather()
	_override_active = false
	_remaining_seconds = 0.0
	_max_duration = 0.0
	_source_unit = null
	_source_team = -1
	_source_runtime = null
	_tick_elapsed = 0.0
	_tracked_effects.clear()
	_transition_depth = 0
	_started = false


func register_local_weather(def: WeatherDef) -> void:
	if def == null or def.content_id == &"":
		return
	_local_weathers[def.content_id] = def


func resolve_weather(weather_id: StringName) -> WeatherDef:
	if weather_id != &"":
		if _local_weathers.has(weather_id):
			return _local_weathers[weather_id] as WeatherDef
		var loaded := WeatherCatalog.get_weather(weather_id)
		if loaded != null:
			return loaded
		if weather_id == WeatherCatalog.CLEAR_WEATHER_ID:
			return WeatherCatalog.default_weather()
		return null
	return WeatherCatalog.default_weather()


func begin() -> void:
	if _battle == null or _started:
		return
	_started = true
	if _active_def == null:
		_active_def = resolve_weather(_active_weather_id)
	var ctx := _make_ctx(null)
	if _active_def != null:
		_active_def.on_enter(ctx)
		for unit in _battle.units.duplicate():
			if unit != null and is_instance_valid(unit) and not unit.is_dead:
				_active_def.on_unit_added(ctx, unit)
	_recompute_all_auras()
	_emit_weather_event("changed", {
		"previous_id": "",
		"initial": true,
		"is_expired": false,
	})


func advance(delta: float) -> void:
	if _battle == null or not _battle.is_running or not _started or delta <= 0.0:
		return
	_advance_ticks(delta)
	if _override_active and _remaining_seconds > 0.0:
		_remaining_seconds = maxf(0.0, _remaining_seconds - delta)
		if _remaining_seconds <= 0.0:
			_revert_to_base(true, null)


func _advance_ticks(delta: float) -> void:
	if _active_def != null and _active_def.tick_interval > 0.0:
		_tick_elapsed += delta
		while _tick_elapsed >= _active_def.tick_interval and _battle.is_running:
			_tick_elapsed -= _active_def.tick_interval
			var ctx := _make_ctx(null)
			_active_def.on_tick(ctx)
			_emit_weather_event("ticked", {})
			UnitTriggerDispatcher.dispatch_weather_ticked(_battle, _active_def, ctx.trace)


func request_weather(
		weather_id: StringName,
		duration: float = 0.0,
		source: Source = null,
		force: bool = false
) -> bool:
	if _battle == null:
		return false
	if source == null:
		source = Source.new(null, null, null)
	var next_def := resolve_weather(weather_id)
	if next_def == null:
		return false
	var prev_def := _active_def
	var prev_id := _active_weather_id

	if not force and _override_active and prev_def != null and weather_id != prev_id:
		if next_def.tier < prev_def.tier:
			_emit_weather_event("blocked", {
				"requested_id": String(weather_id),
				"requested_name": next_def.display_name,
				"requested_tier": next_def.tier,
				"active_tier": prev_def.tier,
				"source_unit": source.unit,
				"trace": source.trace,
			})
			return false

	if weather_id == prev_id:
		return _refresh_weather(weather_id, duration, source.unit, source.runtime, source.trace)

	return _transition_to(weather_id, next_def, duration, source, false)


func _refresh_weather(
		weather_id: StringName,
		duration: float,
		p_source_unit: BattleUnit,
		p_source_runtime: SoulRuntime,
		trace: CombatTrace
) -> bool:
	if duration > 0.0:
		_override_active = true
		_remaining_seconds = maxf(_remaining_seconds, duration)
		_max_duration = maxf(_max_duration, _remaining_seconds)
	else:
		_override_active = (weather_id != _base_weather_id)
		_remaining_seconds = 0.0
		_max_duration = 0.0
	if p_source_unit != null:
		_source_unit = p_source_unit
		_source_team = int(p_source_unit.team)
	if p_source_runtime != null:
		_source_runtime = p_source_runtime
	_emit_weather_event("refreshed", {
		"duration": _remaining_seconds,
		"source_unit": p_source_unit,
		"trace": trace,
	})
	return true


func extend_weather(
		seconds: float,
		p_source_unit: BattleUnit = null,
		trace: CombatTrace = null
) -> bool:
	if seconds <= 0.0 or not _override_active or _remaining_seconds <= 0.0:
		return false
	_remaining_seconds += seconds
	_max_duration = maxf(_max_duration, _remaining_seconds)
	_emit_weather_event("extended", {
		"added": seconds,
		"duration": _remaining_seconds,
		"source_unit": p_source_unit,
		"trace": trace,
	})
	return true


func clear_override(
		p_source_unit: BattleUnit = null,
		trace: CombatTrace = null,
		force: bool = false
) -> bool:
	if not _override_active:
		return false
	if not force and _active_def != null and _active_def.tier > 0:
		_emit_weather_event("blocked", {
			"requested_id": String(_base_weather_id),
			"requested_tier": 0,
			"active_tier": _active_def.tier,
			"source_unit": p_source_unit,
			"trace": trace,
		})
		return false
	return _revert_to_base(false, trace, p_source_unit)


func on_unit_added(unit: BattleUnit) -> void:
	if (
			not _started
			or _active_def == null
			or unit == null
			or not is_instance_valid(unit)
			or unit.is_dead
	):
		return
	_active_def.on_unit_added(_make_ctx(null), unit)


func on_unit_removed(unit: BattleUnit) -> void:
	if unit == null or _tracked_effects.is_empty():
		return
	var keep: Array[Dictionary] = []
	for item in _tracked_effects:
		if item.get("unit", null) != unit:
			keep.append(item)
	_tracked_effects = keep


func track_active_effect(unit: BattleUnit, active_effect: ActiveCombatEffect) -> void:
	if unit == null or active_effect == null:
		return
	for item in _tracked_effects:
		if item.get("unit", null) == unit and item.get("effect", null) == active_effect:
			return
	_tracked_effects.append({
		"unit": unit,
		"effect": active_effect,
	})


func active_id() -> StringName:
	return _active_weather_id


func base_id() -> StringName:
	return _base_weather_id


func active_def() -> WeatherDef:
	return _active_def


func is_weather(weather_id: StringName) -> bool:
	return _active_weather_id == weather_id


func has_tag(tag: StringName) -> bool:
	return _active_def != null and _active_def.has_tag(tag)


func is_override() -> bool:
	return _override_active


func remaining_seconds() -> float:
	return _remaining_seconds


func max_duration() -> float:
	return _max_duration


func source_unit() -> BattleUnit:
	if _source_unit != null and is_instance_valid(_source_unit):
		return _source_unit
	return null


func source_team() -> int:
	return _source_team


func get_hud_label() -> String:
	var base := (
			_active_def.short_label
			if _active_def != null
			and not _active_def.short_label.is_empty()
			else "CLEAR"
	)
	if _override_active and _remaining_seconds > 0.0:
		return "%s %ds" % [base, maxi(1, int(ceilf(_remaining_seconds)))]
	return base


func get_tooltip_text() -> String:
	if _active_def == null:
		return ""
	var lines: Array[String] = []
	var title := _active_def.display_name
	if _override_active and _remaining_seconds > 0.0:
		title += "（剩余 %.1f 秒）" % _remaining_seconds
	lines.append(title)
	if not _active_def.description.is_empty():
		lines.append(_active_def.description)
	var base_def := resolve_weather(_base_weather_id)
	if _override_active and base_def != null and _base_weather_id != _active_weather_id:
		lines.append("地图基础天气：%s" % base_def.display_name)
	return "\n".join(lines)


func get_state() -> Dictionary:
	return {
		"id": String(_active_weather_id),
		"base_id": String(_base_weather_id),
		"display_name": _active_def.display_name if _active_def != null else "",
		"short_label": _active_def.short_label if _active_def != null else "CLEAR",
		"tier": _active_def.tier if _active_def != null else 0,
		"is_override": _override_active,
		"remaining": _remaining_seconds,
		"duration": _max_duration,
		"source_team": _source_team,
	}


func _revert_to_base(
		is_expired: bool,
		trace: CombatTrace,
		p_source_unit: BattleUnit = null
) -> bool:
	var base_def := resolve_weather(_base_weather_id)
	if base_def == null:
		base_def = WeatherCatalog.default_weather()
	return _transition_to(
			_base_weather_id,
			base_def,
			0.0,
			Source.new(p_source_unit, null, trace),
			is_expired
	)


func _transition_to(
		next_id: StringName,
		next_def: WeatherDef,
		duration: float,
		source: Source,
		is_expired: bool
) -> bool:
	if _transition_depth >= MAX_TRANSITION_DEPTH:
		return false
	var override_flag := next_id != _base_weather_id or duration > 0.0
	_transition_depth += 1

	var prev_id := _active_weather_id
	var prev_def := _active_def
	if _started and prev_def != null:
		prev_def.on_exit(_make_ctx(source.trace))
	_clear_tracked_effects()

	_active_weather_id = next_id
	_active_def = next_def
	_override_active = override_flag
	_remaining_seconds = maxf(duration, 0.0) if override_flag else 0.0
	_max_duration = _remaining_seconds
	_source_unit = source.unit
	_source_team = int(source.unit.team) if source.unit != null else -1
	_source_runtime = source.runtime
	_tick_elapsed = 0.0

	_enter_weather(source.trace)

	_emit_weather_event("changed", {
		"previous_id": String(prev_id),
		"initial": false,
		"is_expired": is_expired,
		"source_unit": source.unit,
		"trace": source.trace,
	})
	if _started:
		UnitTriggerDispatcher.dispatch_weather_changed(_battle, _active_def, prev_def, source.trace)

	_transition_depth -= 1
	return true


func _enter_weather(trace: CombatTrace) -> void:
	if _started and _active_def != null:
		var ctx := _make_ctx(trace)
		_active_def.on_enter(ctx)
		for unit in _battle.units.duplicate():
			if unit != null and is_instance_valid(unit) and not unit.is_dead:
				_active_def.on_unit_added(ctx, unit)
	_recompute_all_auras()


func _clear_tracked_effects() -> void:
	if _tracked_effects.is_empty():
		return
	var entries := _tracked_effects.duplicate()
	_tracked_effects.clear()
	for item in entries:
		var unit := item.get("unit", null) as BattleUnit
		var active := item.get("effect", null) as ActiveCombatEffect
		if unit != null and is_instance_valid(unit) and unit.asc != null and active != null:
			unit.asc.remove_active_effect(active)


func _recompute_all_auras() -> void:
	if _battle == null:
		return
	for unit in _battle.units.duplicate():
		if unit != null and is_instance_valid(unit) and not unit.is_dead and unit.soul_loadout != null:
			unit.soul_loadout.recompute_auras()


func _make_ctx(trace: CombatTrace) -> WeatherRuntimeCtx:
	var ctx := WeatherRuntimeCtx.new()
	ctx.battle = _battle
	ctx.weather_system = self
	ctx.weather = _active_def
	ctx.source_unit = _source_unit
	ctx.source_team = _source_team
	ctx.source_runtime = _source_runtime
	ctx.trace = trace if trace != null else CombatTrace.new("weather:" + String(_active_weather_id), null)
	return ctx


func _emit_weather_event(event_type: String, extra: Dictionary) -> void:
	if _battle == null:
		return
	var fields := extra.duplicate()
	fields["weather_id"] = String(_active_weather_id)
	fields["base_id"] = String(_base_weather_id)
	fields["display_name"] = _active_def.display_name if _active_def != null else ""
	fields["short_label"] = _active_def.short_label if _active_def != null else "CLEAR"
	fields["is_override"] = _override_active
	fields["remaining"] = _remaining_seconds
	fields["duration"] = _max_duration
	fields["visual_preset"] = _active_def.visual_preset if _active_def != null else null
	_battle.events.emit_event(
			BattleEvent.CATEGORY_WEATHER,
			event_type,
			fields,
			BattleEvent.IMPORTANCE_IMPORTANT
	)


class Source:
	var unit: BattleUnit
	var runtime: SoulRuntime
	var trace: CombatTrace

	func _init(actor: BattleUnit, soul: SoulRuntime, event_trace: CombatTrace) -> void:
		unit = actor
		runtime = soul
		trace = event_trace
