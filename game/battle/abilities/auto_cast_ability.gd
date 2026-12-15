## @meta_addon: GodotGAS
## @meta_license: MIT

class_name AutoCastAbility extends ChargedAbility

enum ReleaseResult {
	HIT,
	EMPTY,
	CANCELLED,
	STOPPED,
}

enum WaitResult {
	READY,
	CANCELLED,
	STOPPED,
}

var soul_data: SoulData
var soul_runtime: SoulRuntime
var _hit_cue_counts: Dictionary = {}
var _last_used_soul_verb: bool = false
var _last_empty_reasons: Array[String] = []


func _on_charge_received(seconds: float) -> void:
	if soul_runtime != null:
		soul_runtime.add_counter("charges_received", seconds)


func apply_soul(p_soul: SoulData, p_cooldown: float) -> void:
	_hit_cue_counts.clear()
	soul_data = p_soul
	ability_name = p_soul.item_name if p_soul != null and not p_soul.item_name.is_empty() else "魂灵"
	var tag_suffix: String = (
			String(p_soul.content_id)
			if p_soul != null
			and not p_soul.content_id.is_empty()
			else ability_name
	)
	ability_tag = StringName("Skill." + tag_suffix)
	cooldown = p_cooldown


func apply_soul_emotions() -> void:
	if soul_data == null:
		return
	var value := SoulEmotionValues.cooldown_seconds(soul_data)
	if value >= 0.0:
		cooldown = value


func use_ring_mask() -> int:
	return soul_data.use_ring_mask() if soul_data != null else 0


func has_valid_ring_target() -> bool:
	var mask := use_ring_mask()
	if mask <= 0:
		return true
	var battle := _get_battle()
	var owner_unit := owner_asc.get_parent() as BattleUnit if owner_asc != null else null
	if battle == null or owner_unit == null:
		return true
	if owner_unit.team != BattleUnit.Team.PLAYER:
		return true
	var opposing := BattleUnit.opposing_team(owner_unit.team)
	for enemy in battle.units_of_team(opposing):
		if enemy == null or enemy.is_dead:
			continue
		var ring := NineRings.unit_ring_from_origin(
				owner_unit.position,
				enemy.position,
				enemy.body_radius
		)
		if NineRings.mask_contains_ring(mask, ring):
			return true
	return false


func spin_empty() -> void:
	mark_activated()
	reset_charge()
	var battle := _get_battle()
	if (
			battle != null
			and CombatTelemetry.is_unit_detailed(
					owner_asc.get_parent() as BattleUnit if owner_asc != null else null
			)
	):
		var trace := CombatTrace.new("empty_spin:" + ability_name)
		_record_cast("empty_spin", trace, {"detail": "使用范围内无目标，冷却空转"})


func _activate_ability() -> bool:
	var battle := _get_battle()
	var trace := CombatTrace.new("cast:" + ability_name, _trace_from_payload(current_event_payload))
	var total := _cast_times()
	var cd := effective_cooldown()
	_record_cast("attempt", trace, {"cooldown": cd, "cast_times": total})
	if soul_data == null or not soul_data.is_active_soul() or battle == null:
		_record_cast("failed", trace, {"detail": "soul_data 或 battle 为空"})
		return false
	if not can_activate_now():
		_record_cast("blocked", trace, {
			"detail": "激活锁剩余 %.2f 秒" % activation_lock_seconds(),
			"reason": "ACTIVATION_LOCK",
		})
		return false
	mark_activated()

	commit_cost()
	reset_charge()
	if soul_runtime != null:
		soul_runtime.add_counter("activations")
		soul_runtime.set_counter_timestamp("last_activation_t", battle.elapsed_seconds())
	_record_cast("activate", trace, {"cooldown": cd, "cast_times": total})
	_notify_soul_used(trace)

	return await _run_releases(battle, trace, total)


func trigger_free_use(parent_trace: CombatTrace = null) -> bool:
	var battle := _get_battle()
	var caster := _caster_unit()
	if not _can_use_freely(battle, caster):
		return false
	var trace := (
			parent_trace.child("free_use:" + ability_name)
			if parent_trace != null
			else CombatTrace.new("free_use:" + ability_name)
	)
	if soul_runtime != null:
		soul_runtime.add_counter("activations")
		soul_runtime.set_counter_timestamp("last_activation_t", battle.elapsed_seconds())
	_record_cast("activate", trace, {
		"cooldown": effective_cooldown(),
		"cast_times": 1,
		"free_use": true,
	})
	_notify_soul_used(trace)
	_record_release(0, 1, trace)
	var result := _release_once(battle, trace)
	if result == ReleaseResult.EMPTY:
		_log_empty_activation(battle, trace, 1, _last_empty_reasons)
	return result != ReleaseResult.STOPPED and result != ReleaseResult.CANCELLED


func _can_use_freely(battle: BattleManager, caster: BattleUnit) -> bool:
	if (
			soul_data == null
			or not soul_data.is_active_soul()
			or battle == null
			or not battle.is_running
			or caster == null
			or caster.is_dead
	):
		return false
	return true


func _run_releases(battle: BattleManager, trace: CombatTrace, total: int) -> bool:
	var hit_any := false
	for index in total:
		if index > 0:
			var wait_result: WaitResult = await _wait_for_next_release(battle)
			if wait_result == WaitResult.CANCELLED:
				_record_cast("cancelled", trace, {
					"detail": "等待多重触发时被打断",
					"release_index": index,
					"release_count": total,
				})
				return false
			if wait_result == WaitResult.STOPPED:
				return true
			mark_activated()

		if not is_active:
			return false
		_record_release(index, total, trace)
		var result := _release_once(battle, trace)
		match result:
			ReleaseResult.CANCELLED:
				return false
			ReleaseResult.STOPPED:
				return true
			ReleaseResult.HIT:
				hit_any = true

	if not hit_any:
		_log_empty_activation(battle, trace, total, _last_empty_reasons)
	return true


func _record_release(index: int, total: int, trace: CombatTrace) -> void:
	if soul_runtime != null:
		soul_runtime.add_counter("releases")
	_record_cast("release", trace, {
		"release_index": index + 1,
		"release_count": total,
	})


func _wait_for_next_release(battle: BattleManager) -> WaitResult:
	if battle.clock == null:
		return WaitResult.STOPPED
	var caster := _caster_unit()
	while (
			is_active
			and battle.is_running
			and caster != null
			and is_instance_valid(caster)
			and not caster.is_dead
	):
		if not is_frozen() and can_activate_now():
			return WaitResult.READY
		await battle.clock.wait_ticks(1)
	return WaitResult.CANCELLED if not is_active else WaitResult.STOPPED


func _release_once(battle: BattleManager, trace: CombatTrace) -> ReleaseResult:
	_last_empty_reasons.clear()
	_last_used_soul_verb = false
	var caster := _caster_unit()
	if caster == null or caster.is_dead:
		return ReleaseResult.STOPPED
	if not battle.is_running:
		return ReleaseResult.STOPPED
	if soul_data == null:
		return ReleaseResult.EMPTY
	var ctx := SoulCombatCtx.new()
	ctx.owner_unit = caster
	ctx.source_runtime = soul_runtime
	ctx.battle = battle
	ctx.trace = trace
	ctx.ability_name = ability_name
	ctx.cast_ability = self
	ctx.event_tag = SoulEvents.SELF_USED
	ctx.crit_multiplier = roll_crit(battle)
	soul_data.on_use(ctx)
	_last_used_soul_verb = ctx.used_soul_verb
	_last_empty_reasons = ctx.empty_reasons
	return ReleaseResult.HIT if ctx.did_hit else ReleaseResult.EMPTY


func _log_empty_activation(
		_battle: BattleManager,
		trace: CombatTrace,
		release_count: int,
		reasons: Array[String]
) -> void:
	var detail := "没有目标"
	if not reasons.is_empty():
		detail = "；".join(PackedStringArray(reasons))
	var caster := _caster_unit()
	var narrate := _last_used_soul_verb or (caster != null and caster.team == BattleUnit.Team.PLAYER)
	_record_cast("empty", trace, {
		"detail": detail,
		"release_count": release_count,
		"narrate": narrate,
	})
	if narrate and soul_runtime != null:
		soul_runtime.add_counter("empty_casts")


func _cast_times() -> int:
	if (
			soul_runtime != null
			and soul_runtime.attributes != null
			and soul_runtime.attributes.has_key(SoulAttrKeys.MULTICAST)
	):
		return maxi(soul_runtime.attributes.get_int(SoulAttrKeys.MULTICAST, 1), 1)
	if soul_data != null:
		var value := SoulEmotionValues.cast_times(soul_data)
		if value > 0:
			return value
	return 1


func roll_crit(battle: BattleManager) -> float:
	if battle == null or soul_runtime == null or soul_runtime.attributes == null:
		return 1.0
	var chance := soul_runtime.attributes.get_value(SoulAttrKeys.CRIT_CHANCE, 0.0) / 100.0
	if chance <= 0.0 or battle.rng.randf() >= chance:
		return 1.0
	return soul_runtime.attributes.get_value(
			SoulAttrKeys.CRIT_MULTIPLIER, SoulAttrKeys.DEFAULT_CRIT_MULTIPLIER
	)


func play_hit_cue(
		tag: StringName,
		target: BattleUnit,
		step_key: int,
		ring_radius: float = 0.0,
		hit_index: int = 0
) -> void:
	if tag.is_empty():
		return
	if target == null or not is_instance_valid(target) or target.asc == null:
		return
	var count := int(_hit_cue_counts.get(step_key, 0))
	var direction := -1.0 if count % 2 == 0 else 1.0
	_hit_cue_counts[step_key] = count + 1
	var caster := _caster_unit()
	if caster != null and caster.battle != null:
		caster.battle.events.emit_event(BattleEvent.CATEGORY_CUE, "hit_cue", {
			"actor_unit": caster,
			"target_unit": target,
			"cue_tag": String(tag),
			"direction": direction,
			"ring_radius": ring_radius,
			"hit_index": hit_index,
		}, BattleEvent.IMPORTANCE_DETAIL)


func _notify_soul_used(trace: CombatTrace) -> void:
	var caster := _caster_unit()
	var battle := _get_battle()
	if caster == null or battle == null:
		return
	if CombatTelemetry.is_unit_detailed(caster):
		var soul_label := ""
		if soul_runtime != null:
			soul_label = soul_runtime.display_name()
		elif soul_data != null:
			soul_label = soul_data.item_name
		var importance := BattleEvent.IMPORTANCE_DETAIL
		if caster.team == BattleUnit.Team.PLAYER:
			importance = BattleEvent.IMPORTANCE_IMPORTANT
		battle.events.emit_event(BattleEvent.CATEGORY_SOUL, "used", {
			"actor_unit": caster,
			"soul": soul_label,
			"ability": ability_name,
			"trace": trace,
		}, importance)
	caster.notify_soul_used(self, trace)


func _trace_from_payload(payload: Variant) -> CombatTrace:
	if payload is CombatTrace:
		return payload as CombatTrace
	if payload is Dictionary:
		var value: Variant = (payload as Dictionary).get("trace", null)
		if value is CombatTrace:
			return value as CombatTrace
	return null


func caster_unit() -> BattleUnit:
	return _caster_unit()


func get_battle_manager() -> BattleManager:
	return _get_battle()


func _record_cast(type: String, trace: CombatTrace, fields: Dictionary = {}) -> void:
	var battle := _get_battle()
	if battle == null:
		return
	var caster := _caster_unit()
	if not CombatTelemetry.is_unit_detailed(caster):
		if type == "release" and caster != null:
			caster.swing = 1.0
		return
	fields["actor_unit"] = caster
	fields["ability"] = ability_name
	fields["ability_tag"] = String(ability_tag)
	if soul_runtime != null:
		fields["soul"] = soul_runtime.display_name()
	if trace != null:
		fields["trace"] = trace
	var importance := BattleEvent.IMPORTANCE_DETAIL
	if caster != null and caster.team == BattleUnit.Team.PLAYER:
		importance = BattleEvent.IMPORTANCE_IMPORTANT
	battle.events.emit_event(BattleEvent.CATEGORY_CAST, type, fields, importance)


func _caster_unit() -> BattleUnit:
	return owner_asc.get_parent() as BattleUnit


func _get_battle() -> BattleManager:
	var caster := _caster_unit()
	return caster.battle if caster else null
