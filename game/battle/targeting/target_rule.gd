## @meta_addon: GodotGAS
## @meta_license: MIT

class_name TargetRule extends Resource

enum Mode {
	RANDOM,
	REPEAT,
	LOWEST_HP_PERCENT,
	NEAREST,
	ALL,
}

enum Camp {
	ENEMY,
	ALLY,
	SELF,
}

@export var mode: Mode = Mode.RANDOM
@export var count: int = 1
@export var camp: Camp = Camp.ENEMY

## 九环使用范围掩码（0 = 无限）
@export_flags("近一", "近二", "近三", "中一", "中二", "中三", "远一", "远二", "远三") var ring_mask: int = 0

## camp = ALLY 时是否允许选中自己（"治疗最残血的友方（含自己）"）
@export var include_self: bool = false


static func _pick_random(
		candidates: Array[BattleUnit],
		n: int,
		rng: RandomNumberGenerator,
		with_replacement: bool
) -> Array[BattleUnit]:
	var pool := candidates.duplicate()
	var picked: Array[BattleUnit] = []
	var draws := n if with_replacement else mini(n, pool.size())
	for i in draws:
		if pool.is_empty():
			break
		var idx := rng.randi_range(0, pool.size() - 1)
		picked.append(pool[idx])
		if not with_replacement:
			pool.remove_at(idx)
	return picked


static func _shuffle(
		candidates: Array[BattleUnit],
		rng: RandomNumberGenerator
) -> Array[BattleUnit]:
	var pool := candidates.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: BattleUnit = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool


func resolve(caster_asc: CombatComponent, battle: BattleManager) -> Array[Array]:
	var groups: Array[Array] = []
	if caster_asc == null or battle == null:
		return groups

	var caster := caster_asc.get_parent() as BattleUnit
	if caster == null:
		return groups

	if camp == Camp.SELF:
		if not caster.is_dead:
			groups.append([caster])
		return groups

	var wanted_team: BattleUnit.Team = caster.team
	if camp == Camp.ENEMY:
		wanted_team = BattleUnit.opposing_team(caster.team)

	var candidates: Array[BattleUnit] = []
	var team_units := battle.units_of_team(wanted_team)
	var use_rings := ring_mask > 0 and camp == Camp.ENEMY
	if not use_rings:
		_append_team_targets(team_units, caster, candidates)
	else:
		_append_ring_targets(battle, team_units, wanted_team, caster, candidates)

	if candidates.is_empty():
		return groups

	_group_targets(groups, candidates, caster, battle)

	return groups


func _append_team_targets(
		team_units: Array[BattleUnit],
		caster: BattleUnit,
		candidates: Array[BattleUnit]
) -> void:
	for unit in team_units:
		if unit.is_dead:
			continue
		if unit == caster and not include_self:
			continue
		candidates.append(unit)


func _target_ring(unit: BattleUnit, caster: BattleUnit) -> int:
	return (
			NineRings.unit_ring_from_origin(unit.position, caster.position, caster.body_radius)
			if caster.team == BattleUnit.Team.ENEMY and unit.team == BattleUnit.Team.PLAYER
			else NineRings.unit_ring_from_origin(caster.position, unit.position, unit.body_radius)
	)


func _append_ring_targets(
		battle: BattleManager,
		team_units: Array[BattleUnit],
		wanted_team: BattleUnit.Team,
		caster: BattleUnit,
		candidates: Array[BattleUnit]
) -> void:
	var outer_r := NineRings.mask_outer_radius(ring_mask)
	var source: Array[BattleUnit] = team_units
	if is_finite(outer_r) and team_units.size() > 32:
		var query_r := outer_r + caster.body_radius + battle.spatial.max_radius()
		source = battle.units_near(caster.position, query_r)
	for unit in source:
		if unit.is_dead or unit.team != wanted_team:
			continue
		if unit == caster and not include_self:
			continue
		var ring := _target_ring(unit, caster)


		if not NineRings.mask_contains_ring(ring_mask, ring):
			continue
		candidates.append(unit)


func _append_nearest(
		groups: Array[Array],
		candidates: Array[BattleUnit],
		caster: BattleUnit
) -> void:
	if count <= 1:
		var nearest: BattleUnit = null
		var nearest_distance := INF
		for unit in candidates:
			var distance := caster.position.distance_squared_to(unit.position)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = unit
		if nearest != null:
			groups.append([nearest])
	else:
		var sorted := candidates.duplicate()
		sorted.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool:
			return (
					caster.position.distance_squared_to(a.position)
					< caster.position.distance_squared_to(b.position)
			))
		groups.append(sorted.slice(0, mini(count, sorted.size())))


func _group_targets(
		groups: Array[Array],
		candidates: Array[BattleUnit],
		caster: BattleUnit,
		battle: BattleManager
) -> void:
	match mode:
		Mode.ALL:
			groups.append(candidates)
		Mode.RANDOM:
			groups.append(_pick_random(candidates, count, battle.rng, false))
		Mode.REPEAT:
			for i in count:
				var picked := _pick_random(candidates, 1, battle.rng, true)
				if not picked.is_empty():
					groups.append(picked)
		Mode.LOWEST_HP_PERCENT:
			var sorted := _shuffle(candidates, battle.rng)
			sorted.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool:
				return a.health_percent() < b.health_percent())
			groups.append(sorted.slice(0, mini(count, sorted.size())))
		Mode.NEAREST:
			_append_nearest(groups, candidates, caster)
