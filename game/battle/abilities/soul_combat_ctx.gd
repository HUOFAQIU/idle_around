class_name SoulCombatCtx
extends RefCounted

enum EffectAction {
	DEAL_DAMAGE,
	APPLY_BURN,
	APPLY_POISON,
	GAIN_SHIELD,
	HEAL,
	APPLY_REGEN,
	FREEZE_UNIT,
	APPLY_SWIFT,
	APPLY_SLUGGISH,
}

const CLEAR_COLOR := Color(0.0, 0.0, 0.0, 0.0)
const DEFAULT_PROJ_COLOR := Color(1.0, 0.85, 0.4, 1.0)

static var _effect_cache: Dictionary = {}
static var _tick_cache: Dictionary = {}

var owner_unit: BattleUnit
var source_runtime: SoulRuntime
var battle: BattleManager
var trace: CombatTrace
var ability_name: String = ""
var cast_ability: AutoCastAbility
var event_tag: StringName = &""
var event_target: BattleUnit
var event_payload: Dictionary = {}
var crit_multiplier: float = 1.0
var did_hit: bool = false
var used_soul_verb: bool = false
var empty_reasons: Array[String] = []
var _cue_key: int = 0


static func _on_projectile_landed(
		hit_unit: BattleUnit,
		p_owner: BattleUnit,
		p_source_runtime: SoulRuntime,
		p_battle: BattleManager,
		p_trace: CombatTrace,
		p_ability_name: String,
		effect: CombatEffectDef,
		tick_effect: CombatEffectDef,
		magnitude: float,
		duration: float,
		p_crit_multiplier: float,
		hit_cue_tag: StringName,
		p_cast_ability: AutoCastAbility,
		ring_radius: float
) -> void:
	if hit_unit == null or not is_instance_valid(hit_unit) or hit_unit.is_dead:
		return
	if (
			p_owner == null
			or not is_instance_valid(p_owner)
			or p_battle == null
			or not p_battle.is_running
	):
		return
	AbilityEffectApplier.apply_one(
			p_owner.asc,
			p_ability_name,
			1.0,
			p_source_runtime,
			effect,
			hit_unit,
			p_crit_multiplier,
			p_trace,
			magnitude,
			duration
	)
	if tick_effect != null and not hit_unit.is_dead:
		AbilityEffectApplier.apply_one(
				p_owner.asc,
				p_ability_name,
				1.0,
				p_source_runtime,
				tick_effect,
				hit_unit,
				1.0,
				p_trace,
				-1.0,
				0.0
		)
	_emit_hit_cue(
			p_owner,
			hit_unit,
			hit_cue_tag,
			p_cast_ability,
			effect.get_instance_id(),
			ring_radius
	)


static func _is_active_runtime(rt: SoulRuntime) -> bool:
	return rt != null and rt.attributes != null and rt.attributes.get_value(
			SoulAttrKeys.COOLDOWN_MAX,
			0.0
	) > 0.0


static func _emit_hit_cue(
		p_owner: BattleUnit,
		target: BattleUnit,
		hit_cue_tag: StringName,
		p_cast_ability: AutoCastAbility,
		cue_key: int,
		ring_radius: float = 0.0,
		hit_index: int = 0
) -> void:
	if hit_cue_tag == &"":
		return
	if p_cast_ability != null:
		p_cast_ability.play_hit_cue(hit_cue_tag, target, cue_key, ring_radius, hit_index)
		return
	if target == null or not is_instance_valid(target) or target.asc == null:
		return
	if p_owner != null and p_owner.battle != null:
		p_owner.battle.events.emit_event(BattleEvent.CATEGORY_CUE, "hit_cue", {
			"actor_unit": p_owner,
			"target_unit": target,
			"cue_tag": String(hit_cue_tag),
			"direction": 1.0,
			"ring_radius": ring_radius,
			"hit_index": hit_index,
		})


static func _companion_tick_effect(kind: EffectAction) -> CombatEffectDef:
	if (
			kind != EffectAction.APPLY_BURN
			and kind != EffectAction.APPLY_POISON
			and kind != EffectAction.APPLY_REGEN
	):
		return null
	if _tick_cache.has(kind):
		return _tick_cache[kind] as CombatEffectDef

	var tick := CombatEffectDef.new()
	tick.stacking_policy = CombatEffectDef.StackingPolicy.REFRESH_DURATION
	tick.policy = CombatEffectDef.Policy.INFINITE
	tick.max_stacks = 1
	tick.base_amount = 1.0
	match kind:
		EffectAction.APPLY_BURN:
			tick.kind = CombatEffectDef.Kind.BURN_TICK
			tick.period = 0.5
			tick.decay_rate = 0.03
			var cues: Array[StringName] = [GameplayTags.Cue_Status_Burn]
			tick.persistent_cue_tags = cues
			var tags: Array[StringName] = [GameplayTags.State_Burning]
			tick.granted_tags = tags
		EffectAction.APPLY_POISON:
			tick.kind = CombatEffectDef.Kind.POISON_TICK
			tick.period = 1.0
			var app_cues: Array[StringName] = [GameplayTags.Cue_Combat_PoisonApply]
			tick.application_cue_tags = app_cues
			var cues: Array[StringName] = [GameplayTags.Cue_Status_Poison]
			tick.persistent_cue_tags = cues
			tick.periodic_cue_tags = cues.duplicate()
			var tags: Array[StringName] = [GameplayTags.State_Poisoned]
			tick.granted_tags = tags
		EffectAction.APPLY_REGEN:
			tick.kind = CombatEffectDef.Kind.REGEN_TICK
			tick.period = 1.0

	_tick_cache[kind] = tick
	return tick


static func _effect_for(kind: EffectAction) -> CombatEffectDef:
	if _effect_cache.has(kind):
		return _effect_cache[kind] as CombatEffectDef

	var effect := CombatEffectDef.new()
	match kind:
		EffectAction.DEAL_DAMAGE:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.DEAL_DAMAGE
		EffectAction.GAIN_SHIELD:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.GAIN_SHIELD
		EffectAction.HEAL:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.HEAL
		EffectAction.APPLY_BURN:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.APPLY_STATUS
			effect.attribute_name = "burn"
		EffectAction.APPLY_POISON:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.APPLY_STATUS
			effect.attribute_name = "poison"
		EffectAction.APPLY_REGEN:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.APPLY_STATUS
			effect.attribute_name = "regen"
		EffectAction.FREEZE_UNIT:
			effect.policy = CombatEffectDef.Policy.DURATION
			effect.stacking_policy = CombatEffectDef.StackingPolicy.REFRESH_DURATION
			effect.duration = 1.0
			effect.max_stacks = 1
			var cues: Array[StringName] = [GameplayTags.Cue_Status_Freeze]
			effect.persistent_cue_tags = cues
			var tags: Array[StringName] = [GameplayTags.State_Frozen]
			effect.granted_tags = tags
		EffectAction.APPLY_SWIFT:
			effect.policy = CombatEffectDef.Policy.DURATION
			effect.stacking_policy = CombatEffectDef.StackingPolicy.REFRESH_DURATION
			effect.duration = 1.0
			effect.max_stacks = 1
			var tags: Array[StringName] = [GameplayTags.State_Swift]
			effect.granted_tags = tags
			var mod := CombatStatModifier.new()
			mod.attribute_name = "move_speed"
			mod.operation = CombatStatModifier.Operation.PERCENT_ADD
			mod.magnitude = 0.5
			var mods: Array[CombatStatModifier] = [mod]
			effect.modifiers = mods
		EffectAction.APPLY_SLUGGISH:
			effect.policy = CombatEffectDef.Policy.DURATION
			effect.stacking_policy = CombatEffectDef.StackingPolicy.REFRESH_DURATION
			effect.duration = 1.0
			effect.max_stacks = 1
			var tags: Array[StringName] = [GameplayTags.State_Sluggish]
			effect.granted_tags = tags
			var mod := CombatStatModifier.new()
			mod.attribute_name = "move_speed"
			mod.operation = CombatStatModifier.Operation.PERCENT_ADD
			mod.magnitude = -0.5
			var mods: Array[CombatStatModifier] = [mod]
			effect.modifiers = mods
		_:
			return null

	_effect_cache[kind] = effect
	return effect


func attr(key: StringName, fallback: float = 0.0) -> float:
	if source_runtime != null and source_runtime.attributes != null:
		return source_runtime.attributes.get_value(key, fallback)
	return fallback


func attr_int(key: StringName, fallback: int = 0) -> int:
	if source_runtime != null and source_runtime.attributes != null:
		return source_runtime.attributes.get_int(key, fallback)
	return fallback


func ring_mask() -> int:
	if cast_ability != null:
		return cast_ability.use_ring_mask()
	if source_runtime != null and source_runtime.soul != null:
		return source_runtime.soul.use_ring_mask()
	return 0


func is_in_range(unit: BattleUnit) -> bool:
	if unit == null or not is_instance_valid(unit) or unit.is_dead:
		return false
	var mask := ring_mask()
	if mask <= 0:
		return true
	var ring := (
			NineRings.unit_ring_from_origin(unit.position, owner_unit.position, owner_unit.body_radius)
			if owner_unit.team == BattleUnit.Team.ENEMY and unit.team == BattleUnit.Team.PLAYER
			else NineRings.unit_ring_from_origin(owner_unit.position, unit.position, unit.body_radius)
	)
	return NineRings.mask_contains_ring(mask, ring)


func roll_crit() -> float:
	if battle == null or source_runtime == null or source_runtime.attributes == null:
		return 1.0
	var chance := source_runtime.attributes.get_value(SoulAttrKeys.CRIT_CHANCE, 0.0) / 100.0
	if chance <= 0.0 or battle.rng.randf() >= chance:
		return 1.0
	return source_runtime.attributes.get_value(
			SoulAttrKeys.CRIT_MULTIPLIER, SoulAttrKeys.DEFAULT_CRIT_MULTIPLIER
	)


func self_unit() -> BattleUnit:
	if owner_unit != null and is_instance_valid(owner_unit) and not owner_unit.is_dead:
		return owner_unit
	return null


func target_from_event(respect_range: bool = true) -> BattleUnit:
	if event_target == null or not is_instance_valid(event_target) or event_target.is_dead:
		return null
	if respect_range and event_target != owner_unit and not is_in_range(event_target):
		return null
	return event_target


func nearest_enemy() -> BattleUnit:
	var list := nearest_enemies(1)
	return list[0] if not list.is_empty() else null


func nearest_enemies(count: int) -> Array[BattleUnit]:
	return _resolve_units(TargetRule.Camp.ENEMY, TargetRule.Mode.NEAREST, count, false)


func lowest_hp_enemy() -> BattleUnit:
	var list := lowest_hp_enemies(1)
	return list[0] if not list.is_empty() else null


func lowest_hp_enemies(count: int) -> Array[BattleUnit]:
	return _resolve_units(TargetRule.Camp.ENEMY, TargetRule.Mode.LOWEST_HP_PERCENT, count, false)


func random_enemy() -> BattleUnit:
	var list := random_enemies(1)
	return list[0] if not list.is_empty() else null


func random_enemies(count: int) -> Array[BattleUnit]:
	return _resolve_units(TargetRule.Camp.ENEMY, TargetRule.Mode.RANDOM, count, false)


func repeat_enemies(count: int) -> Array[BattleUnit]:
	return _resolve_units(TargetRule.Camp.ENEMY, TargetRule.Mode.REPEAT, count, false)


func all_enemies() -> Array[BattleUnit]:
	return _resolve_units(TargetRule.Camp.ENEMY, TargetRule.Mode.ALL, 1, false)


func line_enemies(half_width: float = 24.0) -> Array[BattleUnit]:
	var aim := nearest_enemy()
	if aim == null or owner_unit == null:
		return []
	var origin := owner_unit.position
	var delta := aim.position - origin
	var dir := delta.normalized() if delta.length_squared() > 0.0001 else Vector2.RIGHT
	var result: Array[BattleUnit] = []
	for enemy in all_enemies():
		var rel := enemy.position - origin
		var proj := rel.dot(dir)
		if proj >= -enemy.body_radius and absf(rel.cross(dir)) <= half_width + enemy.body_radius:
			result.append(enemy)
	result.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool:
		return (a.position - origin).dot(dir) < (b.position - origin).dot(dir)
	)
	return result


func lowest_hp_ally(include_self: bool = true) -> BattleUnit:
	var list := _resolve_units(
			TargetRule.Camp.ALLY,
			TargetRule.Mode.LOWEST_HP_PERCENT,
			1,
			include_self
	)
	return list[0] if not list.is_empty() else null


func all_allies(include_self: bool = true) -> Array[BattleUnit]:
	return _resolve_units(TargetRule.Camp.ALLY, TargetRule.Mode.ALL, 1, include_self)


func self_soul() -> SoulRuntime:
	return source_runtime


func weather_def() -> WeatherDef:
	if battle != null and battle.weather != null:
		return battle.weather.active_def()
	return null


func weather_id() -> StringName:
	if battle != null and battle.weather != null:
		return battle.weather.active_id()
	return &""


func is_weather(id: StringName) -> bool:
	return battle != null and battle.weather != null and battle.weather.is_weather(id)


func has_weather_tag(tag: StringName) -> bool:
	return battle != null and battle.weather != null and battle.weather.has_tag(tag)


func weather_remaining() -> float:
	if battle != null and battle.weather != null:
		return battle.weather.remaining_seconds()
	return 0.0


func set_weather(id: StringName, duration: float = 0.0) -> bool:
	if battle == null or battle.weather == null:
		return false
	return battle.weather.request_weather(id, duration, owner_unit, source_runtime, trace)


func extend_weather(seconds: float) -> bool:
	if battle == null or battle.weather == null:
		return false
	return battle.weather.extend_weather(seconds, owner_unit, trace)


func clear_weather() -> bool:
	if battle == null or battle.weather == null:
		return false
	return battle.weather.clear_override(owner_unit, trace)


func all_souls() -> Array[SoulRuntime]:
	if owner_unit == null:
		return []
	var result: Array[SoulRuntime] = []
	for rt in owner_unit.loadout:
		if rt != null:
			result.append(rt)
	return result


func other_souls() -> Array[SoulRuntime]:
	var result: Array[SoulRuntime] = []
	for rt in all_souls():
		if rt != source_runtime:
			result.append(rt)
	return result


func adjacent_souls(active_only: bool = false) -> Array[SoulRuntime]:
	var result: Array[SoulRuntime] = []
	for rt in all_souls():
		if is_adjacent(rt) and (not active_only or _is_active_runtime(rt)):
			result.append(rt)
	return result


func left_soul(active_only: bool = false) -> SoulRuntime:
	for rt in all_souls():
		if is_left_of_self(rt) and (not active_only or _is_active_runtime(rt)):
			return rt
	return null


func right_soul(active_only: bool = false) -> SoulRuntime:
	for rt in all_souls():
		if is_right_of_self(rt) and (not active_only or _is_active_runtime(rt)):
			return rt
	return null


func same_vessel_souls(include_self: bool = true) -> Array[SoulRuntime]:
	if source_runtime == null:
		return []
	var result: Array[SoulRuntime] = []
	for rt in all_souls():
		if not include_self and rt == source_runtime:
			continue
		if SoulAuraCtx._same_container(rt, source_runtime):
			result.append(rt)
	return result


func is_adjacent(other: SoulRuntime) -> bool:
	return other != null and source_runtime != null and SoulAuraCtx._is_adjacent(
			other,
			source_runtime
	)


func is_left_of_self(other: SoulRuntime) -> bool:
	return other != null and source_runtime != null and SoulAuraCtx._is_left_of(other, source_runtime)


func is_right_of_self(other: SoulRuntime) -> bool:
	return other != null and source_runtime != null and SoulAuraCtx._is_right_of(
			other,
			source_runtime
	)


func pick_random_souls(pool: Array[SoulRuntime], count: int) -> Array[SoulRuntime]:
	if count <= 0 or pool.size() <= count or battle == null:
		return pool.duplicate()
	var picked: Array[SoulRuntime] = []
	var remaining := pool.duplicate()
	for _i in count:
		if remaining.is_empty():
			break
		var idx := battle.rng.randi_range(0, remaining.size() - 1)
		picked.append(remaining[idx])
		remaining.remove_at(idx)
	return picked


func deal_damage(
		targets: Variant,
		amount: float,
		hit_cue: StringName = &"",
		projectile_speed: float = 0.0,
		projectile_color: Color = DEFAULT_PROJ_COLOR
) -> bool:
	return _run_unit_action(
			EffectAction.DEAL_DAMAGE,
			targets,
			amount,
			0.0,
			hit_cue,
			projectile_speed,
			projectile_color
	)


func apply_burn(
		targets: Variant,
		stacks: float,
		hit_cue: StringName = &"",
		projectile_speed: float = 0.0,
		projectile_color: Color = DEFAULT_PROJ_COLOR
) -> bool:
	return _run_unit_action(
			EffectAction.APPLY_BURN,
			targets,
			stacks,
			0.0,
			hit_cue,
			projectile_speed,
			projectile_color
	)


func apply_poison(
		targets: Variant,
		stacks: float,
		hit_cue: StringName = &"",
		projectile_speed: float = 0.0,
		projectile_color: Color = DEFAULT_PROJ_COLOR
) -> bool:
	return _run_unit_action(
			EffectAction.APPLY_POISON,
			targets,
			stacks,
			0.0,
			hit_cue,
			projectile_speed,
			projectile_color
	)


func gain_shield(targets: Variant, amount: float, hit_cue: StringName = &"") -> bool:
	return _run_unit_action(
			EffectAction.GAIN_SHIELD,
			targets,
			amount,
			0.0,
			hit_cue,
			0.0,
			DEFAULT_PROJ_COLOR
	)


func heal(targets: Variant, amount: float, hit_cue: StringName = &"") -> bool:
	return _run_unit_action(EffectAction.HEAL, targets, amount, 0.0, hit_cue, 0.0, DEFAULT_PROJ_COLOR)


func apply_regen(targets: Variant, stacks: float, hit_cue: StringName = &"") -> bool:
	return _run_unit_action(
			EffectAction.APPLY_REGEN,
			targets,
			stacks,
			0.0,
			hit_cue,
			0.0,
			DEFAULT_PROJ_COLOR
	)


func freeze_unit(targets: Variant, duration: float, hit_cue: StringName = &"") -> bool:
	return _run_unit_action(
			EffectAction.FREEZE_UNIT,
			targets,
			-1.0,
			duration,
			hit_cue,
			0.0,
			DEFAULT_PROJ_COLOR
	)


func apply_swift(targets: Variant, duration: float, hit_cue: StringName = &"") -> bool:
	return _run_unit_action(
			EffectAction.APPLY_SWIFT,
			targets,
			-1.0,
			duration,
			hit_cue,
			0.0,
			DEFAULT_PROJ_COLOR
	)


func apply_sluggish(targets: Variant, duration: float, hit_cue: StringName = &"") -> bool:
	return _run_unit_action(
			EffectAction.APPLY_SLUGGISH,
			targets,
			-1.0,
			duration,
			hit_cue,
			0.0,
			DEFAULT_PROJ_COLOR
	)


func grant_effect(
		targets: Variant,
		effect: CombatEffectDef,
		hit_cue: StringName = &"",
		magnitude: float = -1.0,
		duration: float = 0.0
) -> bool:
	if effect == null or owner_unit == null or battle == null or owner_unit.is_dead:
		return false
	var units := _normalize_units(targets)
	if units.is_empty():
		_append_reason("无匹配单位目标")
		return false
	_cue_key += 1
	var key := _cue_key
	var ring_radius := NineRings.mask_visual_outer_radius(ring_mask())
	var hit := false
	var first_target: BattleUnit = null
	var hit_index: int = 0
	for target in units:
		if first_target == null:
			first_target = target
		_apply_unit_effect_pair(
				target,
				effect,
				null,
				magnitude,
				duration,
				hit_cue,
				key,
				ring_radius,
				hit_index
		)
		hit = true
		hit_index += 1
	if hit and first_target != null:
		var kind := "self" if first_target == owner_unit else ("aoe" if units.size() > 1 else "melee")
		_emit_cast_fx(first_target, kind, hit_cue)
		did_hit = true
	return hit


func haste_souls(targets: Variant, seconds: float) -> bool:
	return _run_soul_action(targets, seconds, func(rt: SoulRuntime) -> bool:
		if rt.ability == null or not rt.ability.apply_haste(seconds, trace):
			return false
		UnitTriggerDispatcher.dispatch_self_event(
				owner_unit, GameplayTags.Event_Combat_HasteApplied, owner_unit, trace, {"amount": seconds}
		)
		return true
	)


func slow_souls(targets: Variant, seconds: float) -> bool:
	return _run_soul_action(targets, seconds, func(rt: SoulRuntime) -> bool:
		return rt.ability != null and rt.ability.apply_slow(seconds, trace)
	)


func freeze_souls(targets: Variant, seconds: float) -> bool:
	return _run_soul_action(targets, seconds, func(rt: SoulRuntime) -> bool:
		return rt.ability != null and rt.ability.apply_freeze(seconds, trace)
	)


func charge_souls(targets: Variant, seconds: float) -> bool:
	return _run_soul_action(targets, seconds, func(rt: SoulRuntime) -> bool:
		if rt.ability == null or rt.ability.effective_cooldown() <= 0.0:
			return false
		rt.ability.add_charge(seconds, trace)
		if source_runtime != null:
			source_runtime.add_counter("charges_given", seconds)
		if rt.owner_unit != null and rt.owner_unit.brain != null:
			rt.owner_unit.brain.request_activation(rt.ability, trace)
		return true
	)


func add_soul_attr(targets: Variant, attr_key: StringName, delta: float) -> bool:
	if attr_key == &"":
		return false
	return _run_soul_action(targets, delta, func(rt: SoulRuntime) -> bool:
		if rt.attributes == null:
			return false
		rt.attributes.add_mod(attr_key, delta)
		return true
	, true)


func mul_soul_attr(targets: Variant, attr_key: StringName, ratio: float) -> bool:
	if attr_key == &"":
		return false
	return _run_soul_action(targets, ratio, func(rt: SoulRuntime) -> bool:
		if rt.attributes == null:
			return false
		rt.attributes.add_mod_mul(attr_key, ratio)
		return true
	, true)


func use_self_soul() -> bool:
	var auto_ab := (
			cast_ability
			if cast_ability != null
			else (source_runtime.ability as AutoCastAbility if source_runtime != null else null)
	)
	if auto_ab == null:
		return false
	var ok := auto_ab.trigger_free_use(trace)
	if ok:
		did_hit = true
	return ok


func _run_soul_action(
		targets: Variant,
		amount: float,
		apply_fn: Callable,
		recompute: bool = false
) -> bool:
	used_soul_verb = true
	if owner_unit == null or battle == null or owner_unit.is_dead:
		return false
	if is_zero_approx(amount):
		_append_reason("动作数值为 0")
		return false
	var list := _normalize_souls(targets)
	if list.is_empty():
		_append_reason("无匹配魂灵目标")
		return false
	var hit := false
	for rt in list:
		if bool(apply_fn.call(rt)):
			hit = true
	if hit and recompute and owner_unit.soul_loadout != null:
		owner_unit.soul_loadout.recompute_auras()
	if hit:
		_emit_cast_fx(owner_unit, "self", &"")
		did_hit = true
	else:
		_append_reason("魂灵目标免疫或不可生效")
	return hit


func _run_unit_action(
		kind: EffectAction,
		targets: Variant,
		magnitude: float,
		duration: float,
		hit_cue: StringName,
		projectile_speed: float,
		projectile_color: Color
) -> bool:
	if owner_unit == null or battle == null or owner_unit.is_dead:
		return false
	var units := _normalize_units(targets)
	if units.is_empty():
		_append_reason("无匹配单位目标")
		return false
	var effect := _effect_for(kind)
	if effect == null:
		_append_reason("无可用动作效果")
		return false
	var tick_effect := _companion_tick_effect(kind)
	var ring_radius := NineRings.mask_visual_outer_radius(ring_mask())
	if projectile_speed > 0.0 and cast_ability != null:
		var task := AbilityTaskProjectile.new()
		task.projectile_landed.connect(
				_on_projectile_landed.bind(
						owner_unit, source_runtime, battle, trace, ability_name,
						effect, tick_effect, magnitude, duration, crit_multiplier, hit_cue, cast_ability, ring_radius
			)
		)
		task.execute(owner_unit, units, projectile_speed, projectile_color)
		_emit_cast_fx(units[0], "ranged", hit_cue, projectile_color)
		did_hit = true
		return true

	_cue_key += 1
	var key := _cue_key
	var hit := false
	var first_target: BattleUnit = null
	var hit_index: int = 0
	for target in units:
		if first_target == null:
			first_target = target
		_apply_unit_effect_pair(
				target,
				effect,
				tick_effect,
				magnitude,
				duration,
				hit_cue,
				key,
				ring_radius,
				hit_index
		)
		hit = true
		hit_index += 1
	if hit and first_target != null:
		var cast_kind := "self" if first_target == owner_unit else ("aoe" if units.size() > 1 else "melee")
		_emit_cast_fx(first_target, cast_kind, hit_cue)
		did_hit = true
	return hit


func _apply_unit_effect_pair(
		target: BattleUnit,
		effect: CombatEffectDef,
		tick_effect: CombatEffectDef,
		magnitude: float,
		duration: float,
		hit_cue: StringName,
		cue_key: int,
		ring_radius: float,
		hit_index: int = 0
) -> void:
	AbilityEffectApplier.apply_one(
			owner_unit.asc, ability_name, 1.0, source_runtime, effect, target,
			crit_multiplier, trace, magnitude, duration
	)
	if tick_effect != null and not target.is_dead:
		AbilityEffectApplier.apply_one(
				owner_unit.asc, ability_name, 1.0, source_runtime, tick_effect, target, 1.0, trace, -1.0, 0.0
		)
	_emit_hit_cue(owner_unit, target, hit_cue, cast_ability, cue_key, ring_radius, hit_index)


func _resolve_units(
		camp: TargetRule.Camp,
		mode: TargetRule.Mode,
		count: int,
		include_self: bool
) -> Array[BattleUnit]:
	var result: Array[BattleUnit] = []
	if owner_unit == null or owner_unit.asc == null or battle == null:
		return result
	var rule := TargetRule.new()
	rule.camp = camp
	rule.mode = mode
	rule.count = maxi(count, 1)
	rule.ring_mask = ring_mask() if camp == TargetRule.Camp.ENEMY else 0
	rule.include_self = include_self
	var groups := rule.resolve(owner_unit.asc, battle)
	for group in groups:
		for u in group:
			if u is BattleUnit and is_instance_valid(u) and not (u as BattleUnit).is_dead:
				result.append(u as BattleUnit)
	return result


func _normalize_units(raw: Variant) -> Array[BattleUnit]:
	var units: Array[BattleUnit] = []
	if raw is BattleUnit:
		var u := raw as BattleUnit
		if is_instance_valid(u) and not u.is_dead:
			units.append(u)
		return units
	if raw is Array:
		for item in raw as Array:
			if item is BattleUnit and is_instance_valid(item) and not (item as BattleUnit).is_dead:
				units.append(item as BattleUnit)
	return units


func _normalize_souls(raw: Variant) -> Array[SoulRuntime]:
	var souls: Array[SoulRuntime] = []
	if raw is SoulRuntime:
		souls.append(raw as SoulRuntime)
		return souls
	if raw is Array:
		for item in raw as Array:
			if item is SoulRuntime:
				souls.append(item as SoulRuntime)
	return souls


func _append_reason(text: String) -> void:
	if not text.is_empty() and not empty_reasons.has(text):
		empty_reasons.append(text)


func _emit_cast_fx(
		target: BattleUnit,
		kind: String,
		hit_cue_tag: StringName,
		tint: Color = CLEAR_COLOR
) -> void:
	if (
			owner_unit == null
			or not is_instance_valid(owner_unit)
			or owner_unit.team != BattleUnit.Team.PLAYER
	):
		return
	if owner_unit.battle == null:
		return
	var vessel: SoulVesselData = (
			source_runtime.slot.vessel
			if source_runtime != null and source_runtime.slot != null
			else null
	)
	owner_unit.battle.events.emit_event(BattleEvent.CATEGORY_CUE, "cast_fx", {
		"actor_unit": owner_unit,
		"target_unit": target if target != null and is_instance_valid(target) else owner_unit,
		"soul_data": source_runtime.soul if source_runtime != null else null,
		"vessel": vessel,
		"cast_kind": kind,
		"cue_tag": String(hit_cue_tag),
		"tint": tint,
	}, BattleEvent.IMPORTANCE_DETAIL)
