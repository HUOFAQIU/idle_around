class_name CombatNarrator extends RefCounted

const PLAYER_HIT_LOG_INTERVAL_MSEC: int = 150
const ENEMY_DEATH_LOG_LIMIT: int = 16

var _battle: BattleManager
var _last_player_hit_log_msec: int = -1000


func _init(battle: BattleManager) -> void:
	_battle = battle
	if _battle == null:
		return
	_battle.events.unit_asc_ready.connect(_on_unit_asc_ready)
	_battle.events.soul_runtime_created.connect(_on_soul_runtime_created)
	_battle.events.emitted.connect(_on_event)


func _on_unit_asc_ready(unit: BattleUnit) -> void:
	if unit == null or unit.asc == null:
		return
	unit.died.connect(_on_unit_died)
	if not _should_narrate_unit(unit):
		return
	unit.asc.effect_received.connect(_on_effect_received.bind(unit))
	unit.asc.periodic_effect_ticked.connect(_on_periodic_effect_ticked.bind(unit))
	unit.asc.active_effect_added.connect(_on_active_effect_added.bind(unit))
	unit.asc.active_effect_removed.connect(_on_active_effect_removed.bind(unit))


func _on_soul_runtime_created(
		unit: BattleUnit,
		ability: ChargedAbility,
		_runtime: SoulRuntime
) -> void:
	if ability == null:
		return
	if unit != null and not _should_narrate_unit(unit):
		return
	ability.status_applied.connect(_on_status_applied.bind(ability))
	ability.status_expired.connect(_on_status_expired.bind(ability))
	ability.charge_added.connect(_on_charge_added.bind(ability))


func _on_event(event: BattleEvent) -> void:
	match event.category:
		BattleEvent.CATEGORY_CAST:
			_on_cast_event(event)
		BattleEvent.CATEGORY_TRIGGER:
			if event.type == "fired":
				_on_trigger_fired(event)
		BattleEvent.CATEGORY_BATTLE:
			if event.type == "drop":
				_on_drop(event)
		BattleEvent.CATEGORY_WEATHER:
			_on_weather_event(event)


func _on_cast_event(event: BattleEvent) -> void:
	var color := CombatTelemetrySchema.category_color(BattleEvent.CATEGORY_CAST)
	var caster: BattleUnit = event.fields.get("actor_unit", null)
	if caster != null and not _should_narrate_unit(caster):
		return
	var ability := String(event.fields.get("ability", ""))
	match event.type:
		"targets":
			_log("%s 施放【%s】→ %s" % [
				_unit_label(caster),
				ability,
				String(event.fields.get("targets", "")),
			], color)
		"soul_targets":
			var names: Array[String] = []
			for target_name in event.fields.get("targets", []):
				names.append(String(target_name))
			_log("%s 施放【%s】→ %s" % [
				_unit_label(caster),
				ability,
				"、".join(names),
			], color)
		"empty":
			if bool(event.fields.get("narrate", false)):
				_log("%s 的【%s】空放了（%s）" % [
					_unit_label(caster),
					ability,
					String(event.fields.get("detail", "没有目标")),
				], Color.GRAY)
		"projectiles_finished":
			var missed := int(event.fields.get("missed", 0))
			if missed > 0:
				_log("%s 的【%s】有 %d 支空了" % [_unit_label(caster), ability, missed], Color.GRAY)


func _on_trigger_fired(event: BattleEvent) -> void:
	var color := CombatTelemetrySchema.category_color(BattleEvent.CATEGORY_SOUL)
	var soul := String(event.fields.get("soul", ""))
	var label := String(event.fields.get("trigger", ""))
	var count := int(event.fields.get("targets", 0))
	var trigger_name := String(event.fields.get("trigger_name", ""))
	if count > 1:
		_log("%s 触发【%s】：%d 个目标" % [soul, label, count], color)
	elif not trigger_name.is_empty():
		_log("%s 触发【%s】" % [soul, trigger_name], color)


func _on_weather_event(event: BattleEvent) -> void:
	var color := CombatTelemetrySchema.category_color(BattleEvent.CATEGORY_WEATHER)
	var wname := String(event.fields.get("display_name", event.fields.get("weather_id", "")))
	match event.type:
		"changed":
			var is_initial := bool(event.fields.get("initial", false))
			var is_expired := bool(event.fields.get("is_expired", false))
			var duration := float(event.fields.get("duration", 0.0))
			if is_initial:
				_log("当前天气：【%s】" % wname, color)
			elif is_expired:
				_log("天气恢复为【%s】" % wname, color)
			elif duration > 0.0:
				_log("天气变为【%s】（%.1f 秒）" % [wname, duration], color)
			else:
				_log("天气变为【%s】" % wname, color)
		"refreshed":
			var duration := float(event.fields.get("duration", 0.0))
			if duration > 0.0:
				_log("天气【%s】刷新为 %.1f 秒" % [wname, duration], color)
		"extended":
			var added := float(event.fields.get("added", 0.0))
			var duration := float(event.fields.get("duration", 0.0))
			_log("天气【%s】延长 %.1f 秒（剩余 %.1f 秒）" % [wname, added, duration], color)
		"blocked":
			var req_name := String(event.fields.get("requested_name", event.fields.get("requested_id", "")))
			_log("天气【%s】未能覆盖当前【%s】" % [req_name, wname], Color.GRAY)


func _on_drop(event: BattleEvent) -> void:
	var unit: BattleUnit = event.fields.get("actor_unit", null)
	var item := String(event.fields.get("item", ""))
	if bool(event.fields.get("success", false)):
		_log(
				"%s 掉落了【%s】" % [_unit_label(unit), item],
				CombatTelemetrySchema.category_color(BattleEvent.CATEGORY_BATTLE)
		)
	else:
		_log("仓库已满，【%s】掉落丢失" % item, Color.YELLOW)


func _on_effect_received(
		_source_asc: CombatComponent,
		spec: CombatEffectSpec,
		unit: BattleUnit
) -> void:
	if not _should_narrate(spec):
		return
	var health_delta := float(spec.calculated_deltas.get("health", 0.0))
	var shield_delta := float(spec.calculated_deltas.get("shield", 0.0))
	if is_zero_approx(health_delta) and shield_delta >= 0.0:
		return
	if _throttle_player_hit(unit, health_delta):
		return

	var current := unit.health_attr.current_value
	var old_value := current - health_delta
	var source_name := CombatNames.source_name(spec)
	var effect_name := CombatNames.effect_name(spec)
	var critical := spec.has_tag(GameplayTags.Event_Combat_Critical)
	var crit_suffix := "（暴击）" if critical else ""

	if shield_delta < 0.0:
		_log_shield_absorb(unit, -shield_delta, source_name, effect_name)
	if health_delta < 0.0:
		_log("%s 受到【%s】（来自 %s）%.0f 点伤害%s，HP %.0f → %.0f"
				% [
					unit.unit_name,
					effect_name,
					source_name,
					-health_delta,
					crit_suffix,
					old_value,
					current,
				], GameColors.CRIT if critical else GameColors.DAMAGE)
	elif health_delta > 0.0:
		_log("%s 回复 %.0f 点生命%s，HP %.0f → %.0f"
				% [unit.unit_name, health_delta, crit_suffix, old_value, current], GameColors.HEAL)


func _should_narrate(spec: CombatEffectSpec) -> bool:
	if spec == null or spec.effect_def is PassiveEffect:
		return false
	if spec.period > 0.0:
		return false
	return true


func _throttle_player_hit(unit: BattleUnit, health_delta: float) -> bool:
	if (
			unit.team == BattleUnit.Team.PLAYER
			and health_delta < 0.0
			and not CombatTelemetry.record_detail_globally
			and unit.health_attr.current_value > 0.0
	):
		var now_msec := Time.get_ticks_msec()
		if now_msec - _last_player_hit_log_msec < PLAYER_HIT_LOG_INTERVAL_MSEC:
			return true
		_last_player_hit_log_msec = now_msec
	return false


func _on_periodic_effect_ticked(
		_active_effect: ActiveCombatEffect,
		spec: CombatEffectSpec,
		unit: BattleUnit
) -> void:
	if spec == null:
		return
	var def := spec.effect_def
	if def == null or not def.is_periodic_status_tick():
		return
	var health_delta := float(spec.calculated_deltas.get("health", 0.0))
	var shield_delta := float(spec.calculated_deltas.get("shield", 0.0))
	if shield_delta < 0.0:
		_log_shield_absorb(
				unit,
				-shield_delta,
				CombatNames.source_name(spec),
				CombatNames.effect_name(spec)
		)
	if health_delta < 0.0:
		_log_periodic_damage(unit, def, -health_delta, spec)
	elif health_delta > 0.0:
		_log_periodic_heal(unit, def, health_delta, spec)


func _log_shield_absorb(
		unit: BattleUnit,
		amount: float,
		source_name: String,
		effect_name: String
) -> void:
	if amount <= 0.0:
		return
	_log("%s 的护盾吸收 %.0f 点【%s】伤害（来自 %s）"
			% [unit.unit_name, amount, effect_name, source_name], GameColors.SHIELD)


func _log_periodic_damage(
		unit: BattleUnit,
		def: CombatEffectDef,
		damage: float,
		spec: CombatEffectSpec
) -> void:
	if damage <= 0.0:
		return
	var old_value := unit.health_attr.current_value + damage
	_log("%s 受到【%s】（来自 %s）%.0f 点伤害，HP %.0f → %.0f" % [
		unit.unit_name,
		CombatNames.effect_name(spec),
		CombatNames.source_name(spec),
		damage,
		old_value,
		unit.health_attr.current_value,
	], def.log_color())


func _log_periodic_heal(
		unit: BattleUnit,
		def: CombatEffectDef,
		amount: float,
		spec: CombatEffectSpec
) -> void:
	if amount <= 0.0:
		return
	var old_value := unit.health_attr.current_value - amount
	_log("%s 受到【%s】（来自 %s）影响，恢复 %.0f 点生命，HP %.0f → %.0f" % [
		unit.unit_name,
		CombatNames.effect_name(spec),
		CombatNames.source_name(spec),
		amount,
		old_value,
		unit.health_attr.current_value,
	], def.log_color())


func _on_active_effect_added(active_effect: ActiveCombatEffect, unit: BattleUnit) -> void:
	var def := active_effect.get_effect_def()
	if (
			unit.is_dead
			or def == null
			or def.policy == CombatEffectDef.Policy.INSTANT
			or def is PassiveEffect
	):
		return
	if _has_suppressed_state_log(active_effect):
		return
	var duration_text := (
			"持续"
			if def.policy == CombatEffectDef.Policy.INFINITE
			else "%.1f 秒" % active_effect.time_remaining
	)
	var effect_name := CombatNames.effect_name(active_effect.spec)
	_log("%s 获得状态【%s】（%s）" % [unit.unit_name, effect_name, duration_text], GameColors.status_color(effect_name))


func _on_active_effect_removed(active_effect: ActiveCombatEffect, unit: BattleUnit) -> void:
	var def := active_effect.get_effect_def()
	if (
			unit.is_dead
			or def == null
			or def.policy == CombatEffectDef.Policy.INSTANT
			or def is PassiveEffect
	):
		return
	if _has_suppressed_state_log(active_effect):
		return
	_log("%s 的状态【%s】结束" % [unit.unit_name, CombatNames.effect_name(active_effect.spec)], Color.GRAY)


func _has_suppressed_state_log(active_effect: ActiveCombatEffect) -> bool:
	return (
			active_effect != null
			and active_effect.spec != null
			and active_effect.spec.has_tag(BattleUnit.SUPPRESS_STATE_LOG_TAG)
	)


func _on_unit_died(unit: BattleUnit) -> void:
	if (
			unit != null
			and unit.team == BattleUnit.Team.ENEMY
			and not _should_narrate_unit(unit)
			and _battle != null
			and _battle.enemies.size() > ENEMY_DEATH_LOG_LIMIT
	):
		return
	_log("%s 倒下了！" % unit.unit_name, Color("#ffcc44"))


func _on_status_applied(
		status_name: String,
		seconds: float,
		_trace: CombatTrace,
		ability: ChargedAbility
) -> void:
	_log("%s 获得状态【%s】（%.1f 秒）" % [ability.ability_name, status_name, seconds], GameColors.status_color(status_name))


func _on_status_expired(status_name: String, ability: ChargedAbility) -> void:
	_log("%s 的状态【%s】结束" % [ability.ability_name, status_name], Color.GRAY)


func _on_charge_added(
		seconds: float,
		_old_seconds: float,
		_new_seconds: float,
		_trace: CombatTrace,
		ability: ChargedAbility
) -> void:
	_log("%s 获得充能（%.1f 秒）" % [ability.ability_name, seconds], GameColors.CHARGE)


func _log(text: String, color: Color = Color.WHITE) -> void:
	if _battle != null:
		_battle.log_line(text, color)


func _unit_label(unit: BattleUnit) -> String:
	return unit.unit_name if unit != null and is_instance_valid(unit) else "???"


func _should_narrate_unit(unit: BattleUnit) -> bool:
	if unit == null:
		return true
	return CombatTelemetry.is_unit_detailed(unit)
