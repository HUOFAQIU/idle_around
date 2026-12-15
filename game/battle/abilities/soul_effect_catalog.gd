class_name SoulEffectCatalog
extends RefCounted

enum Action {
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

static var _effect_cache: Dictionary = {}
static var _tick_cache: Dictionary = {}


static func effect_for(kind: Action) -> CombatEffectDef:
	if _effect_cache.has(kind):
		return _effect_cache[kind] as CombatEffectDef

	var effect := CombatEffectDef.new()
	match kind:
		Action.DEAL_DAMAGE:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.DEAL_DAMAGE
		Action.GAIN_SHIELD:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.GAIN_SHIELD
		Action.HEAL:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.HEAL
		Action.APPLY_BURN:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.APPLY_STATUS
			effect.attribute_name = "burn"
		Action.APPLY_POISON:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.APPLY_STATUS
			effect.attribute_name = "poison"
		Action.APPLY_REGEN:
			effect.policy = CombatEffectDef.Policy.INSTANT
			effect.kind = CombatEffectDef.Kind.APPLY_STATUS
			effect.attribute_name = "regen"
		Action.FREEZE_UNIT:
			effect.policy = CombatEffectDef.Policy.DURATION
			effect.stacking_policy = CombatEffectDef.StackingPolicy.REFRESH_DURATION
			effect.duration = 1.0
			effect.max_stacks = 1
			var cues: Array[StringName] = [GameplayTags.Cue_Status_Freeze]
			effect.persistent_cue_tags = cues
			var tags: Array[StringName] = [GameplayTags.State_Frozen]
			effect.granted_tags = tags
		Action.APPLY_SWIFT, Action.APPLY_SLUGGISH:
			_configure_speed_effect(effect, kind == Action.APPLY_SWIFT)
		_:
			return null

	_effect_cache[kind] = effect
	return effect


static func companion_tick_effect(kind: Action) -> CombatEffectDef:
	if (
			kind != Action.APPLY_BURN
			and kind != Action.APPLY_POISON
			and kind != Action.APPLY_REGEN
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
		Action.APPLY_BURN:
			tick.kind = CombatEffectDef.Kind.BURN_TICK
			tick.period = 0.5
			tick.decay_rate = 0.03
			var cues: Array[StringName] = [GameplayTags.Cue_Status_Burn]
			tick.persistent_cue_tags = cues
			var tags: Array[StringName] = [GameplayTags.State_Burning]
			tick.granted_tags = tags
		Action.APPLY_POISON:
			tick.kind = CombatEffectDef.Kind.POISON_TICK
			tick.period = 1.0
			var app_cues: Array[StringName] = [GameplayTags.Cue_Combat_PoisonApply]
			tick.application_cue_tags = app_cues
			var cues: Array[StringName] = [GameplayTags.Cue_Status_Poison]
			tick.persistent_cue_tags = cues
			tick.periodic_cue_tags = cues.duplicate()
			var tags: Array[StringName] = [GameplayTags.State_Poisoned]
			tick.granted_tags = tags
		Action.APPLY_REGEN:
			tick.kind = CombatEffectDef.Kind.REGEN_TICK
			tick.period = 1.0

	_tick_cache[kind] = tick
	return tick


static func _configure_speed_effect(effect: CombatEffectDef, swift: bool) -> void:
	effect.policy = CombatEffectDef.Policy.DURATION
	effect.stacking_policy = CombatEffectDef.StackingPolicy.REFRESH_DURATION
	effect.duration = 1.0
	effect.max_stacks = 1
	effect.granted_tags = [GameplayTags.State_Swift if swift else GameplayTags.State_Sluggish]
	var mod := CombatStatModifier.new()
	mod.attribute_name = "move_speed"
	mod.operation = CombatStatModifier.Operation.PERCENT_ADD
	mod.magnitude = 0.5 if swift else -0.5
	effect.modifiers = [mod]
