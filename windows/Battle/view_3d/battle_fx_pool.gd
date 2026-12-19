class_name BattleFxPool
extends RefCounted

const MAX_HIT_LIGHTS := 4
const HIT_LIGHT_BUDGET := 4.2
const MERGE_DISTANCE := 1.85
const BOLT_LIGHT := Color(0.59, 0.74, 1.0)
const ICE_LIGHT := Color(0.38, 0.90, 1.0)
const POISON_LIGHT := Color(0.60, 1.0, 0.29)
const SLAM_LIGHT := Color(1.0, 0.67, 0.32)
const AXE_LIGHT := Color(1.0, 0.76, 0.36)
const SLAM_SHADER := preload("res://windows/Battle/shaders/ground_slam_3d.gdshader")
const SLAM_ROCK_COLOR := Color(0.58, 0.44, 0.30, 1.0)
const SLAM_DUST_COLOR := Color(0.94, 0.78, 0.48, 0.95)

var _particles := FxParticlesPool.new()
var _rings := FxRingsPool.new()
var _slams := FxRingsPool.new()
var _slashes := FxSlashesPool.new()
var _axes := FxAxePool.new()
var _thrusts := FxThrustsPool.new()
var _bolts := FxBoltsPool.new()
var _loot := FxLootPool.new()
var _projectiles := FxProjectilesPool.new()
var _lights: Array[HitLight] = []


func init(owner: Node3D) -> void:
	_particles.init(owner)
	_rings.init(owner)
	_slams.init(owner, SLAM_SHADER)
	_slashes.init(owner)
	_axes.init(owner)
	_thrusts.init(owner)
	_bolts.init(owner)
	_loot.init(owner, _rings)
	_projectiles.init(owner)
	for _i in range(MAX_HIT_LIGHTS):
		var lamp := HitLight.new()
		lamp.extinguish()
		lamp.light_specular = 0.25
		lamp.omni_attenuation = 1.35
		owner.add_child(lamp)
		_lights.append(lamp)


func get_ring_material() -> ShaderMaterial:
	return _rings.get_material()


func get_spark_material() -> ShaderMaterial:
	return _particles.get_spark_material()


func get_puff_material() -> ShaderMaterial:
	return _particles.get_puff_material()


func get_slash_material() -> ShaderMaterial:
	return _slashes.get_material()


func clear() -> void:
	_particles.clear()
	_rings.clear()
	_slams.clear()
	_slashes.clear()
	_axes.clear()
	_thrusts.clear()
	_bolts.clear()
	_loot.clear()
	_projectiles.clear()
	for lamp in _lights:
		lamp.extinguish()


func _flash(pos: Vector3, tint: Color, energy: float, radius: float, duration: float) -> void:
	# invariant: 同一片地面只留最强的闪光，远处的新命中可复用已变暗的灯。
	var slot: HitLight = null
	var weakest: HitLight = null
	for lamp in _lights:
		if lamp.life > 0.0 and lamp.position.distance_squared_to(pos) < MERGE_DISTANCE * MERGE_DISTANCE:
			if lamp.strength() >= energy:
				return
			slot = lamp
		if weakest == null or lamp.strength() < weakest.strength():
			weakest = lamp
	if slot == null:
		if weakest == null or weakest.strength() >= energy:
			return
		slot = weakest
	else:
		_extinguish_nearby_lights(slot, pos)
	slot.position = pos
	slot.light_color = tint
	slot.omni_range = radius
	slot.peak = energy
	slot.duration = duration
	slot.life = 1.0


func _extinguish_nearby_lights(slot: HitLight, pos: Vector3) -> void:
	for lamp in _lights:
		if (
				lamp != slot
				and lamp.life > 0.0
				and lamp.position.distance_squared_to(pos) < MERGE_DISTANCE * MERGE_DISTANCE
		):
			lamp.extinguish()


func _step_lights(dt: float) -> void:
	# invariant: 限幅只作用于本帧输出，不改变每盏灯自身的衰减曲线。
	var total: float = 0.0
	for lamp in _lights:
		if lamp.life <= 0.0:
			continue
		lamp.life = maxf(0.0, lamp.life - dt / lamp.duration)
		if lamp.life <= 0.0:
			lamp.extinguish()
		total += lamp.strength()
	if total <= 0.0:
		return
	var scale := minf(1.0, HIT_LIGHT_BUDGET / total)
	for lamp in _lights:
		if lamp.life > 0.0:
			lamp.light_energy = lamp.strength() * scale
			lamp.visible = true


func spawn_sparks(pos: Vector3, count: int, col: Color, spd: float = 3.8) -> void:
	_particles.spawn_sparks(pos, count, col, spd)


func spawn_status_particles(pos: Vector3, count: int, col: Color, rise_speed: float = 1.8) -> void:
	_particles.spawn_status_particles(pos, count, col, rise_speed)


func spawn_wisp_streak(
		from_pos: Vector3,
		to_pos: Vector3,
		col: Color,
		dur: float = 0.12,
		scale_val: float = 1.0
) -> void:
	_particles.spawn_wisp_streak(from_pos, to_pos, col, dur, scale_val)


func spawn_cast_motes(origin_pos: Vector3, col: Color, count: int = 4) -> void:
	_particles.spawn_cast_motes(origin_pos, col, count)


func spawn_ring(pos: Vector3, radius: float, cue: BattleCueDef) -> void:
	_rings.spawn(pos, cue.color, Vector2(radius, 0.16), cue.duration, cue.rise)


func spawn_poison(hit_pos: Vector3, scale_val: float, cue: BattleCueDef) -> void:
	_particles.spawn_poison(hit_pos, clampf(scale_val, 0.8, 1.8), cue)
	_flash(hit_pos + Vector3.UP * 0.55, POISON_LIGHT, 0.64, 1.85, 0.23)


func spawn_ground_slam(center: Vector3, radius: float, cue: BattleCueDef) -> void:
	_slams.spawn(center, cue.color, Vector2(radius, 0.16), cue.duration, cue.rise)
	_particles.spawn_slam_burst(center, radius, SLAM_ROCK_COLOR, SLAM_DUST_COLOR)
	_flash(center + Vector3.UP * 1.05, SLAM_LIGHT, 1.4, 3.2, 0.18)


func sync_projectiles(nodes: Array[SoulProjectile], to_3d_fn: Callable) -> void:
	_projectiles.sync(nodes, to_3d_fn, _particles)


func spawn_bolt(
		a: Vector3,
		b: Vector3,
		col: Color = FxBoltsPool.DEFAULT_BOLT_COLOR,
		dur: float = FxBoltsPool.DEFAULT_DURATION
) -> void:
	if a.distance_squared_to(b) < 0.0001:
		return
	_bolts.spawn(a, b, col, dur)
	_flash(b + Vector3.UP * 0.55, BOLT_LIGHT, 3.2, 3.3, 0.22)
	_flash(a, BOLT_LIGHT, 1.2, 2.45, 0.16)


func spawn_trident_thrust(
		from_pos: Vector3,
		to_pos: Vector3,
		cue: BattleCueDef,
		override_length: float = 0.0
) -> void:
	_thrusts.spawn(from_pos, to_pos, cue, override_length)
	_flash(to_pos + Vector3.UP * 1.18, ICE_LIGHT, 2.0, 2.9, 0.24)


func spawn_claw_slash(
		pos: Vector3,
		direction: float = 1.0,
		scale: float = 1.65,
		col: Color = FxSlashesPool.DEFAULT_SLASH_COLOR
) -> void:
	_slashes.spawn(pos, direction, scale, col)


func spawn_axe_throw(
		from_pos: Vector3,
		hit_pos: Vector3,
		cue: BattleCueDef,
		scale_mult: float = 1.0
) -> void:
	_axes.spawn(from_pos, hit_pos, cue, scale_mult)


func _on_axe_impact(hit_pos: Vector3) -> void:
	_flash(hit_pos + Vector3.UP * 0.35, AXE_LIGHT, 1.25, 2.2, 0.14)


func spawn_shatter(pos: Vector3, sc: float, col: Color, dir: Vector3) -> void:
	_particles.spawn_shatter(pos, sc, col, dir)


func spawn_loot_drop(pos: Vector3, target_pos: Vector3, col: Color, importance: int = 0) -> void:
	_loot.spawn_drop(pos, target_pos, col, importance, _particles)


func step(dt: float, height_fn: Callable) -> void:
	_axes.step(dt, _particles, _on_axe_impact)
	_step_lights(dt)
	_particles.step_debris(dt, height_fn)
	var sc := _particles.step_sparks_begin(dt)
	sc = _loot.step_orbs(dt, sc, _particles)
	_particles.step_sparks_commit(sc)
	_loot.step_beams(dt)
	_bolts.step(dt)
	_slashes.step(dt)
	_thrusts.step(dt)
	_rings.step(dt)
	_slams.step(dt)


class HitLight:
	extends OmniLight3D

	var peak: float = 0.0
	var life: float = 0.0
	var duration: float = 0.0

	func strength() -> float:
		return peak * life * life

	func extinguish() -> void:
		life = 0.0
		visible = false
		light_energy = 0.0
