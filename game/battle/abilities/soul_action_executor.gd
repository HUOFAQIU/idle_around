class_name SoulActionExecutor
extends RefCounted

const CLEAR_COLOR := Color(0.0, 0.0, 0.0, 0.0)

static var _effect_cache: Dictionary = {}
static var _tick_cache: Dictionary = {}


static func execute(
	action: SoulAction,
	owner_unit: BattleUnit,
	source_runtime: SoulRuntime,
	battle: BattleManager,
	trace: CombatTrace,
	ability_name: String,
	event_target: BattleUnit = null,
	crit_multiplier: float = 1.0,
	cast_ability: AutoCastAbility = null,
	empty_reasons: Array[String] = []
) -> bool:
	if action == null or owner_unit == null or battle == null or owner_unit.is_dead:
		return false
	if action.is_soul_verb():
		return _execute_soul_verb(action, owner_unit, source_runtime, battle, trace, empty_reasons)
	return _execute_unit_verb(
		action, owner_unit, source_runtime, battle, trace, ability_name, event_target, crit_multiplier, cast_ability, empty_reasons
	)


static func _execute_soul_verb(
	action: SoulAction,
	owner_unit: BattleUnit,
	source_runtime: SoulRuntime,
	battle: BattleManager,
	trace: CombatTrace,
	empty_reasons: Array[String]
) -> bool:
	var attrs: SoulAttributes = source_runtime.attributes if source_runtime != null else null
	var amount := action.resolve_amount(attrs)
	if is_zero_approx(amount):
		_append_reason(empty_reasons, "动作数值为 0")
		return false

	var targets := _resolve_soul_targets(action, owner_unit, source_runtime, battle)
	if targets.is_empty():
		_append_reason(empty_reasons, "无匹配魂灵目标")
		return false

	var hit := false
	var need_aura_recompute := false
	for target in targets:
		if target == null:
			continue
		if _apply_soul_verb_to_target(action, owner_unit, source_runtime, target, amount, trace):
			hit = true
			if action.verb == SoulAction.Verb.MODIFY_SOUL_ATTR:
				need_aura_recompute = true

	if need_aura_recompute and owner_unit.soul_loadout != null:
		owner_unit.soul_loadout.recompute_auras()
	if hit:
		_emit_cast_fx(owner_unit, owner_unit, source_runtime, "self", &"")
	else:
		_append_reason(empty_reasons, "魂灵目标免疫或不可生效")
	return hit


static func _execute_unit_verb(
	action: SoulAction,
	owner_unit: BattleUnit,
	source_runtime: SoulRuntime,
	battle: BattleManager,
	trace: CombatTrace,
	ability_name: String,
	event_target: BattleUnit,
	crit_multiplier: float,
	cast_ability: AutoCastAbility,
	empty_reasons: Array[String]
) -> bool:
	var attrs: SoulAttributes = source_runtime.attributes if source_runtime != null else null
	var effect := _effect_for_action(action)
	if effect == null:
		_append_reason(empty_reasons, "无可用动作效果")
		return false
	var tick_effect := _companion_tick_effect(action.verb)

	var ring_mask := 0
	if cast_ability != null and cast_ability.has_method("use_ring_mask"):
		ring_mask = cast_ability.use_ring_mask()
	elif source_runtime != null and source_runtime.soul != null:
		ring_mask = source_runtime.soul.use_ring_mask()
	var groups := _resolve_unit_groups(action, owner_unit, battle, event_target, ring_mask)
	if groups.is_empty():
		_append_reason(empty_reasons, "无匹配单位目标")
		return false

	var amount := action.resolve_amount(attrs)
	var duration := action.resolve_duration(attrs)
	var ring_radius := NineRings.mask_visual_outer_radius(ring_mask)
	var magnitude := amount if _uses_magnitude(action.verb) else -1.0

	if action.projectile_speed > 0.0 and cast_ability != null:
		return _launch_action_projectiles(
			action, groups, owner_unit, source_runtime, battle, trace,
			ability_name, effect, tick_effect, magnitude, duration, crit_multiplier, cast_ability, ring_radius
		)

	var hit := false
	var first_target: BattleUnit = null
	for group in groups:
		for unit in group:
			var target := unit as BattleUnit
			if target == null or target.is_dead:
				continue
			if first_target == null:
				first_target = target
			var group_crit := crit_multiplier
			if action.unit_target_mode == SoulAction.UnitTargetMode.REPEAT_ENEMY and cast_ability != null:
				group_crit = cast_ability.roll_crit(battle)
			_apply_unit_effect_pair(
				owner_unit, source_runtime, target, ability_name, effect, tick_effect,
				magnitude, duration, group_crit, trace, action.hit_cue_tag, cast_ability, action.get_instance_id(), ring_radius
			)
			hit = true
	if hit and first_target != null:
		var kind := "melee"
		if first_target == owner_unit:
			kind = "self"
		elif action.unit_target_mode == SoulAction.UnitTargetMode.ALL_ENEMIES:
			kind = "aoe"
		_emit_cast_fx(owner_unit, first_target, source_runtime, kind, action.hit_cue_tag)
	return hit




static func _apply_soul_verb_to_target(
	action: SoulAction,
	owner_unit: BattleUnit,
	source_runtime: SoulRuntime,
	target: SoulRuntime,
	amount: float,
	trace: CombatTrace
) -> bool:
	match action.verb:
		SoulAction.Verb.HASTE_SOUL:
			if target.ability == null or not target.ability.apply_haste(amount, trace):
				return false
			UnitTriggerDispatcher.dispatch_self_event(
				owner_unit, GameplayTags.Event_Combat_HasteApplied, owner_unit, trace, {"amount": amount}
			)
			return true
		SoulAction.Verb.SLOW_SOUL:
			return target.ability != null and target.ability.apply_slow(amount, trace)
		SoulAction.Verb.FREEZE_SOUL:
			return target.ability != null and target.ability.apply_freeze(amount, trace)
		SoulAction.Verb.CHARGE_SOUL:
			if target.ability == null or target.ability.effective_cooldown() <= 0.0:
				return false
			target.ability.add_charge(amount, trace)
			if source_runtime != null:
				source_runtime.add_counter("charges_given", amount)
			if target.owner_unit != null and target.owner_unit.brain != null:
				target.owner_unit.brain.request_activation(target.ability, trace)
			return true
		SoulAction.Verb.MODIFY_SOUL_ATTR:
			if action.target_attr_key == &"" or target.attributes == null:
				return false
			if action.modify_op == SoulAction.ModifyOp.MUL:
				target.attributes.add_mod_mul(action.target_attr_key, amount)
			else:
				target.attributes.add_mod(action.target_attr_key, amount)
			return true
	return false


static func _launch_action_projectiles(
	action: SoulAction,
	groups: Array,
	owner_unit: BattleUnit,
	source_runtime: SoulRuntime,
	battle: BattleManager,
	trace: CombatTrace,
	ability_name: String,
	effect: CombatEffectDef,
	tick_effect: CombatEffectDef,
	magnitude: float,
	duration: float,
	crit_multiplier: float,
	cast_ability: AutoCastAbility,
	ring_radius: float = 0.0
) -> bool:
	var flat_targets: Array[BattleUnit] = []
	for group in groups:
		for unit in group:
			if unit is BattleUnit and not (unit as BattleUnit).is_dead:
				flat_targets.append(unit as BattleUnit)
	if flat_targets.is_empty():
		return false
	var task := AbilityTask_Projectile.new()
	task.projectile_landed.connect(
		_on_action_projectile_landed.bind(
			owner_unit, source_runtime, battle, trace, ability_name,
			effect, tick_effect, magnitude, duration, crit_multiplier, action.hit_cue_tag, cast_ability, ring_radius
		)
	)
	task.execute(owner_unit, flat_targets, action.projectile_speed, action.projectile_color)
	_emit_cast_fx(owner_unit, flat_targets[0], source_runtime, "ranged", action.hit_cue_tag, action.projectile_color)
	return true


static func _apply_unit_effect_pair(
	owner_unit: BattleUnit,
	source_runtime: SoulRuntime,
	target: BattleUnit,
	ability_name: String,
	effect: CombatEffectDef,
	tick_effect: CombatEffectDef,
	magnitude: float,
	duration: float,
	crit_multiplier: float,
	trace: CombatTrace,
	hit_cue_tag: StringName,
	cast_ability: AutoCastAbility,
	cue_key: int,
	ring_radius: float = 0.0
) -> void:
	AbilityEffectApplier.apply_one(
		owner_unit.asc, ability_name, 1.0, source_runtime, effect, target, crit_multiplier, trace, magnitude, duration
	)
	if tick_effect != null and not target.is_dead:
		AbilityEffectApplier.apply_one(
			owner_unit.asc, ability_name, 1.0, source_runtime, tick_effect, target, 1.0, trace, -1.0, 0.0
		)
	_emit_hit_cue(owner_unit, target, hit_cue_tag, cast_ability, cue_key, ring_radius)


static func _on_action_projectile_landed(
	hit_unit: BattleUnit,
	owner_unit: BattleUnit,
	source_runtime: SoulRuntime,
	battle: BattleManager,
	trace: CombatTrace,
	ability_name: String,
	effect: CombatEffectDef,
	tick_effect: CombatEffectDef,
	magnitude: float,
	duration: float,
	crit_multiplier: float,
	hit_cue_tag: StringName,
	cast_ability: AutoCastAbility,
	ring_radius: float = 0.0
) -> void:
	if hit_unit == null or not is_instance_valid(hit_unit) or hit_unit.is_dead:
		return
	if owner_unit == null or not is_instance_valid(owner_unit) or battle == null or not battle.is_running:
		return
	AbilityEffectApplier.apply_one(
		owner_unit.asc,
		ability_name,
		1.0,
		source_runtime,
		effect,
		hit_unit,
		crit_multiplier,
		trace,
		magnitude,
		duration
	)
	if tick_effect != null and not hit_unit.is_dead:
		AbilityEffectApplier.apply_one(
			owner_unit.asc,
			ability_name,
			1.0,
			source_runtime,
			tick_effect,
			hit_unit,
			1.0,
			trace,
			-1.0,
			0.0
		)
	_emit_hit_cue(owner_unit, hit_unit, hit_cue_tag, cast_ability, effect.get_instance_id(), ring_radius)


static func _resolve_soul_targets(
	action: SoulAction,
	owner_unit: BattleUnit,
	source_runtime: SoulRuntime,
	battle: BattleManager
) -> Array[SoulRuntime]:
	var pool: Array[SoulRuntime] = []
	var candidates := owner_unit.loadout
	if action.soul_filter == null:
		if source_runtime != null:
			pool.append(source_runtime)
		return pool

	for entry in candidates:
		if entry == null:
			continue
		if action.soul_filter.matches(entry, source_runtime):
			pool.append(entry)

	if action.soul_count <= 0 or pool.size() <= action.soul_count:
		return pool
	var picked: Array[SoulRuntime] = []
	var remaining := pool.duplicate()
	for i in action.soul_count:
		if remaining.is_empty():
			break
		var idx := battle.rng.randi_range(0, remaining.size() - 1)
		picked.append(remaining[idx] as SoulRuntime)
		remaining.remove_at(idx)
	return picked


static func _resolve_unit_groups(
	action: SoulAction,
	owner_unit: BattleUnit,
	battle: BattleManager,
	event_target: BattleUnit,
	ring_mask: int = 0
) -> Array:
	if action.unit_target_mode == SoulAction.UnitTargetMode.EVENT_TARGET:
		if event_target != null and is_instance_valid(event_target) and not event_target.is_dead:
			if ring_mask <= 0:
				return [[event_target]]
			var ring := (
				NineRings.unit_ring_from_origin(event_target.position, owner_unit.position, owner_unit.body_radius)
				if owner_unit.team == BattleUnit.Team.ENEMY and event_target.team == BattleUnit.Team.PLAYER
				else NineRings.unit_ring_from_origin(owner_unit.position, event_target.position, event_target.body_radius)
			)
			if NineRings.mask_contains_ring(ring_mask, ring):
				return [[event_target]]
		return []

	var rule := TargetRule.new()
	rule.count = maxi(action.unit_count, 1)
	rule.ring_mask = ring_mask
	rule.include_self = action.include_self
	match action.unit_target_mode:
		SoulAction.UnitTargetMode.SELF:
			rule.camp = TargetRule.Camp.SELF
		SoulAction.UnitTargetMode.RANDOM_ENEMY:
			rule.camp = TargetRule.Camp.ENEMY
			rule.mode = TargetRule.Mode.RANDOM
		SoulAction.UnitTargetMode.REPEAT_ENEMY:
			rule.camp = TargetRule.Camp.ENEMY
			rule.mode = TargetRule.Mode.REPEAT
		SoulAction.UnitTargetMode.LOWEST_HP_ALLY:
			rule.camp = TargetRule.Camp.ALLY
			rule.mode = TargetRule.Mode.LOWEST_HP_PERCENT
		SoulAction.UnitTargetMode.LOWEST_HP_ENEMY:
			rule.camp = TargetRule.Camp.ENEMY
			rule.mode = TargetRule.Mode.LOWEST_HP_PERCENT
		SoulAction.UnitTargetMode.NEAREST_ENEMY:
			rule.camp = TargetRule.Camp.ENEMY
			rule.mode = TargetRule.Mode.NEAREST
		SoulAction.UnitTargetMode.ALL_ENEMIES:
			rule.camp = TargetRule.Camp.ENEMY
			rule.mode = TargetRule.Mode.ALL
		SoulAction.UnitTargetMode.ALL_ALLIES:
			rule.camp = TargetRule.Camp.ALLY
			rule.mode = TargetRule.Mode.ALL
	return rule.resolve(owner_unit.asc, battle)


static func _uses_magnitude(verb: SoulAction.Verb) -> bool:
	return (
		verb == SoulAction.Verb.DEAL_DAMAGE
		or verb == SoulAction.Verb.APPLY_BURN
		or verb == SoulAction.Verb.APPLY_POISON
		or verb == SoulAction.Verb.GAIN_SHIELD
		or verb == SoulAction.Verb.HEAL
		or verb == SoulAction.Verb.APPLY_REGEN
	)


static func _companion_tick_effect(verb: SoulAction.Verb) -> CombatEffectDef:
	if (
		verb != SoulAction.Verb.APPLY_BURN
		and verb != SoulAction.Verb.APPLY_POISON
		and verb != SoulAction.Verb.APPLY_REGEN
	):
		return null
	if _tick_cache.has(verb):
		return _tick_cache[verb] as CombatEffectDef

	var tick := CombatEffectDef.new()
	tick.stacking_policy = CombatEffectDef.StackingPolicy.REFRESH_DURATION
	tick.policy = CombatEffectDef.Policy.INFINITE
	tick.max_stacks = 1
	tick.base_amount = 1.0
	match verb:
		SoulAction.Verb.APPLY_BURN:
			tick.kind = CombatEffectDef.Kind.BURN_TICK
			tick.period = 0.5
			tick.decay_rate = 0.03
			var cues: Array[StringName] = [GameplayTags.Cue_Status_Burn]
			tick.persistent_cue_tags = cues
			var tags: Array[StringName] = [GameplayTags.State_Burning]
			tick.granted_tags = tags
		SoulAction.Verb.APPLY_POISON:
			tick.kind = CombatEffectDef.Kind.POISON_TICK
			tick.period = 1.0
			var app_cues: Array[StringName] = [GameplayTags.Cue_Combat_PoisonApply]
			tick.application_cue_tags = app_cues
			var cues: Array[StringName] = [GameplayTags.Cue_Status_Poison]
			tick.persistent_cue_tags = cues
			var tags: Array[StringName] = [GameplayTags.State_Poisoned]
			tick.granted_tags = tags
		SoulAction.Verb.APPLY_REGEN:
			tick.kind = CombatEffectDef.Kind.REGEN_TICK
			tick.period = 1.0

	_tick_cache[verb] = tick
	return tick


static func _effect_for_action(action: SoulAction) -> CombatEffectDef:
	if action.verb == SoulAction.Verb.GRANT_UNIT_EFFECT:
		return action.custom_effect
	if _effect_cache.has(action.verb):
		return _effect_cache[action.verb] as CombatEffectDef

	var effect := CombatEffectDef.new()
	match action.verb:
		SoulAction.Verb.DEAL_DAMAGE:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.DEAL_DAMAGE
		SoulAction.Verb.GAIN_SHIELD:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.GAIN_SHIELD
		SoulAction.Verb.HEAL:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.HEAL
		SoulAction.Verb.APPLY_BURN:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.APPLY_STATUS
			effect.attribute_name = "burn"
		SoulAction.Verb.APPLY_POISON:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.APPLY_STATUS
			effect.attribute_name = "poison"
		SoulAction.Verb.APPLY_REGEN:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.APPLY_STATUS
			effect.attribute_name = "regen"
		SoulAction.Verb.FREEZE_UNIT:
			effect.policy = CombatEffectDef.Policy.DURATION
			effect.stacking_policy = CombatEffectDef.StackingPolicy.REFRESH_DURATION
			effect.duration = 1.0
			effect.max_stacks = 1
			var cues: Array[StringName] = [GameplayTags.Cue_Status_Freeze]
			effect.persistent_cue_tags = cues
			var tags: Array[StringName] = [GameplayTags.State_Frozen]
			effect.granted_tags = tags
		SoulAction.Verb.APPLY_SWIFT:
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
		SoulAction.Verb.APPLY_SLUGGISH:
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

	_effect_cache[action.verb] = effect
	return effect


static func _append_reason(reasons: Array[String], text: String) -> void:
	if not text.is_empty() and not reasons.has(text):
		reasons.append(text)


static func _emit_cast_fx(
	owner_unit: BattleUnit,
	target: BattleUnit,
	source_runtime: SoulRuntime,
	kind: String,
	hit_cue_tag: StringName,
	tint: Color = CLEAR_COLOR
) -> void:
	if owner_unit == null or not is_instance_valid(owner_unit) or owner_unit.team != BattleUnit.Team.PLAYER:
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


static func _emit_hit_cue(
	owner_unit: BattleUnit,
	target: BattleUnit,
	hit_cue_tag: StringName,
	cast_ability: AutoCastAbility,
	cue_key: int,
	ring_radius: float = 0.0
) -> void:
	if hit_cue_tag == &"":
		return
	if cast_ability != null:
		cast_ability.play_hit_cue(hit_cue_tag, target, cue_key, ring_radius)
		return
	if target == null or not is_instance_valid(target) or target.asc == null:
		return
	if owner_unit != null and owner_unit.battle != null:
		owner_unit.battle.events.emit_event(BattleEvent.CATEGORY_CUE, "hit_cue", {
			"actor_unit": owner_unit,
			"target_unit": target,
			"cue_tag": String(hit_cue_tag),
			"direction": 1.0,
			"ring_radius": ring_radius,
		})
