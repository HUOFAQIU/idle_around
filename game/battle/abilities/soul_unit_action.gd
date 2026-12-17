class_name SoulUnitAction
extends RefCounted

const CLEAR_COLOR := Color(0.0, 0.0, 0.0, 0.0)
const DEFAULT_PROJ_COLOR := Color(1.0, 0.85, 0.4, 1.0)

var source := AbilityEffectApplier.new()
var battle: BattleManager
var cast: AutoCastAbility
var effect: CombatEffectDef
var tick_effect: CombatEffectDef
var crit_multiplier: float = 1.0
var ring_radius: float = 0.0
var magnitude: float
var duration: float
var hit_cue: StringName
var speed: float
var color: Color


static func normalize_units(raw: Variant) -> Array[BattleUnit]:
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


static func emit_cast_fx(
		source_applier: AbilityEffectApplier,
		target: BattleUnit,
		kind: String,
		hit_cue_tag: StringName = &"",
		tint: Color = CLEAR_COLOR
) -> void:
	var owner_unit := source_applier.owner
	var source_runtime := source_applier.soul_runtime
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
	var target_unit := target if target != null and is_instance_valid(target) else owner_unit
	owner_unit.battle.events.emit_event(BattleEvent.CATEGORY_CUE, "cast_fx", {
		"actor_unit": owner_unit,
		"target_unit": target_unit,
		"soul_data": source_runtime.combat_soul if source_runtime != null else null,
		"vessel": vessel,
		"cast_kind": kind,
		"cue_tag": String(hit_cue_tag),
		"tint": tint,
	}, BattleEvent.IMPORTANCE_DETAIL)


static func emit_self_cast_fx(owner_unit: BattleUnit, source_runtime: SoulRuntime) -> void:
	var applier := AbilityEffectApplier.new()
	applier.owner = owner_unit
	applier.soul_runtime = source_runtime
	emit_cast_fx(applier, owner_unit, "self", &"")


static func _on_projectile_landed(hit_unit: BattleUnit, action: SoulUnitAction) -> void:
	if hit_unit == null or not is_instance_valid(hit_unit) or hit_unit.is_dead:
		return
	if not is_instance_valid(action.source.owner):
		return
	if action.battle == null or not action.battle.is_running:
		return
	action.apply_unit_effect_pair(hit_unit, action.effect.get_instance_id())


func _init(
		amount: float,
		seconds: float,
		cue: StringName,
		projectile_speed: float = 0.0,
		projectile_color: Color = DEFAULT_PROJ_COLOR
) -> void:
	magnitude = amount
	duration = seconds
	hit_cue = cue
	speed = projectile_speed
	color = projectile_color


func execute(units: Array[BattleUnit], cue_key: int) -> bool:
	if speed > 0.0 and cast != null:
		var task := AbilityTaskProjectile.new()
		task.projectile_landed.connect(_on_projectile_landed.bind(self))
		task.execute(source.owner, units, speed, color)
		emit_cast_fx(source, units[0], "ranged", hit_cue, color)
		return true

	for i in units.size():
		apply_unit_effect_pair(units[i], cue_key, i)
	_finish_direct_hit(units[0], units.size())
	return true


func apply_unit_effect_pair(
		target: BattleUnit,
		cue_key: int,
		hit_index: int = 0
) -> void:
	source.apply_one(effect, target, crit_multiplier, magnitude, duration)
	if tick_effect != null and not target.is_dead:
		source.apply_one(tick_effect, target, 1.0)
	_emit_hit_cue(target, cue_key, hit_index)


func _emit_hit_cue(target: BattleUnit, cue_key: int, hit_index: int) -> void:
	if hit_cue == &"":
		return
	if cast != null:
		cast.play_hit_cue(hit_cue, target, cue_key, ring_radius, hit_index)
		return
	if target == null or not is_instance_valid(target) or target.asc == null:
		return
	var p_owner := source.owner
	if p_owner != null and p_owner.battle != null:
		p_owner.battle.events.emit_event(BattleEvent.CATEGORY_CUE, "hit_cue", {
			"actor_unit": p_owner,
			"target_unit": target,
			"cue_tag": String(hit_cue),
			"direction": 1.0,
			"ring_radius": ring_radius,
			"hit_index": hit_index,
		})


func _finish_direct_hit(first_target: BattleUnit, count: int) -> void:
	if first_target != null:
		var kind := "self" if first_target == source.owner else ("aoe" if count > 1 else "melee")
		emit_cast_fx(source, first_target, kind, hit_cue)
