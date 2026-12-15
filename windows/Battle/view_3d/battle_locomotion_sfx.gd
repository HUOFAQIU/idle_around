class_name BattleLocomotionSfx
extends RefCounted

const HOP_LAND_U: float = 0.90
const STEP_PHASE_INTERVAL: float = TAU
const ATTEN_NEAR_M: float = 2.5
const ATTEN_SPAN_M: float = 22.0

var _grass_enabled: bool = true
var _dirt_clearing_radius: float = 2.0
var _last_phase: Dictionary = {}
var _was_moving: Dictionary = {}


func set_grass_env(grass_enabled: bool, dirt_radius: float) -> void:
	_grass_enabled = grass_enabled
	_dirt_clearing_radius = maxf(dirt_radius, 0.0)


func clear() -> void:
	_last_phase.clear()
	_was_moving.clear()


func step(battle: BattleManager, sfx: BattleSfxPool) -> void:
	if battle == null or sfx == null:
		return
	var origin: Vector2 = battle.player.position if battle.player != null else Vector2.ZERO
	var next_phase: Dictionary = {}
	var next_moving: Dictionary = {}
	for u in battle.enemies:
		if u != null and not u.is_dead:
			_step_unit(u, origin, sfx, next_phase, next_moving)
	_step_friends(battle, origin, sfx, next_phase, next_moving)
	_last_phase = next_phase
	_was_moving = next_moving


func _step_friends(
		battle: BattleManager,
		origin: Vector2,
		sfx: BattleSfxPool,
		next_phase: Dictionary,
		next_moving: Dictionary
) -> void:
	for u in battle.players:
		if u != null and u != battle.player and u.is_friend and not u.is_dead:
			_step_unit(u, origin, sfx, next_phase, next_moving)


func _step_unit(
		u: BattleUnit,
		origin: Vector2,
		sfx: BattleSfxPool,
		next_phase: Dictionary,
		next_moving: Dictionary
) -> void:
	var uid: int = u.get_instance_id()
	var cur_phase: float = u.anim_phase
	var active_move: bool = u.is_moving or u.anim_state == BattleUnit.AnimState.LANDING
	next_phase[uid] = cur_phase
	next_moving[uid] = active_move
	if not _last_phase.has(uid):
		return
	var prev_phase: float = float(_last_phase[uid])
	var prev_moving: bool = bool(_was_moving.get(uid, false))
	if not (active_move or prev_moving):
		return
	var triggered := false
	if u.hop_move_sync:
		triggered = _landed(cur_phase, prev_phase)
	else:
		triggered = (
				u.is_moving
				and cur_phase > prev_phase
				and int(floor(cur_phase / STEP_PHASE_INTERVAL)) > int(floor(prev_phase / STEP_PHASE_INTERVAL))
		)
	if triggered and not sfx.muted:
		_emit_step_sfx(u, origin, sfx)


func _landed(cur_phase: float, prev_phase: float) -> bool:
	var crossed := (
			cur_phase > prev_phase
			and int(floor(cur_phase / TAU - HOP_LAND_U)) > int(floor(prev_phase / TAU - HOP_LAND_U))
	)
	var prev_u: float = fposmod(prev_phase, TAU) / TAU
	var finished_land := (
			prev_phase > 0.0
			and is_zero_approx(cur_phase)
			and prev_u > 0.35
			and prev_u < HOP_LAND_U
	)
	return crossed or finished_land


func _emit_step_sfx(u: BattleUnit, origin: Vector2, sfx: BattleSfxPool) -> void:
	var dist_3d: float = (u.position - origin).length() * BattleWorldPresenter.LOGIC_TO_3D_SCALE
	var dist_t: float = 1.0 - clampf((dist_3d - ATTEN_NEAR_M) / ATTEN_SPAN_M, 0.0, 1.0)
	var tier_vol_mult: float = (
			1.45
			if u.tier == MonsterData.Tier.BOSS
			else (1.15 if u.tier == MonsterData.Tier.ELITE else 1.0)
	)
	var move_pitch: float = (
			0.62
			if u.tier == MonsterData.Tier.BOSS
			else (0.85 if u.tier == MonsterData.Tier.ELITE else 1.0)
	)
	var move_sfx: String = _resolve_move_sfx(u)
	var move_vol: float = minf(lerpf(0.16, 0.34, dist_t) * tier_vol_mult, 0.65)
	sfx.play(move_sfx, move_vol, move_pitch)
	if _grass_enabled and dist_3d > _dirt_clearing_radius:
		var grass_mult: float = (
				1.35
				if u.tier == MonsterData.Tier.BOSS
				else (1.10 if u.tier == MonsterData.Tier.ELITE else 1.0)
		)
		var grass_pitch: float = 0.78 if u.tier == MonsterData.Tier.BOSS else 1.0
		var grass_vol: float = minf(lerpf(0.14, 0.30, dist_t) * grass_mult, 0.55)
		sfx.play("grass_rustle", grass_vol, grass_pitch)


func _resolve_move_sfx(u: BattleUnit) -> String:
	if u.monster_data != null and not u.monster_data.move_sfx_name.is_empty():
		return u.monster_data.move_sfx_name
	return "slime_hop" if u.hop_move_sync else "step_soft"
