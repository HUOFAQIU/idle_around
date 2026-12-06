class_name BattleFxPool
extends RefCounted

const SLAM_OUTER_COLOR := Color(0.98, 0.85, 0.54, 0.94)
const SLAM_INNER_COLOR := Color(0.88, 0.64, 0.36, 0.88)
const SLAM_ROCK_COLOR := Color(0.58, 0.44, 0.30, 1.0)
const SLAM_DUST_COLOR := Color(0.94, 0.78, 0.48, 0.95)

var _particles := FxParticlesPool.new()
var _rings := FxRingsPool.new()
var _slashes := FxSlashesPool.new()
var _thrusts := FxThrustsPool.new()
var _bolts := FxBoltsPool.new()
var _loot := FxLootPool.new()
var _projectiles := FxProjectilesPool.new()


func init(owner: Node3D) -> void:
	_particles.init(owner)
	_rings.init(owner)
	_slashes.init(owner)
	_thrusts.init(owner)
	_bolts.init(owner)
	_loot.init(owner)
	_projectiles.init(owner)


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
	_slashes.clear()
	_thrusts.clear()
	_bolts.clear()
	_loot.clear()
	_projectiles.clear()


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


func spawn_ring(
	pos: Vector3,
	col: Color,
	radius: float = 1.2,
	dur: float = 0.36,
	width: float = 0.16,
	rise_y: float = 0.0
) -> void:
	_rings.spawn(pos, col, radius, dur, width, rise_y)


func spawn_ground_slam(center: Vector3, radius: float = 9.5) -> void:
	_rings.spawn(center, SLAM_OUTER_COLOR, radius, 0.42, 0.18, 0.08)
	_rings.spawn(center, SLAM_INNER_COLOR, radius * 0.54, 0.32, 0.24, 0.14)
	_particles.spawn_slam_burst(center, radius, SLAM_ROCK_COLOR, SLAM_DUST_COLOR)


func sync_projectiles(nodes: Array, to_3d_fn: Callable) -> void:
	_projectiles.sync(nodes, to_3d_fn, _particles)


func spawn_bolt(
	a: Vector3,
	b: Vector3,
	col: Color = FxBoltsPool.DEFAULT_BOLT_COLOR,
	dur: float = 1.0,
	width: float = 0.09,
	segs: int = 6
) -> void:
	_bolts.spawn(a, b, col, dur, width, segs)


func spawn_trident_thrust(
	from_pos: Vector3,
	to_pos: Vector3,
	width: float = 2.1,
	col: Color = FxThrustsPool.DEFAULT_THRUST_COLOR,
	dur: float = FxThrustsPool.DEFAULT_DURATION,
	override_length: float = 0.0
) -> void:
	_thrusts.spawn(from_pos, to_pos, width, col, dur, override_length)


func spawn_claw_slash(
	pos: Vector3,
	direction: float = 1.0,
	scale: float = 1.65,
	col: Color = FxSlashesPool.DEFAULT_SLASH_COLOR
) -> void:
	_slashes.spawn(pos, direction, scale, col)


func spawn_shatter(pos: Vector3, sc: float, col: Color, dir: Vector3) -> void:
	_particles.spawn_shatter(pos, sc, col, dir)


func spawn_loot_drop(pos: Vector3, target_pos: Vector3, col: Color, importance: int = 0) -> void:
	_loot.spawn_drop(pos, target_pos, col, importance, _rings, _particles)


func step(dt: float, height_fn: Callable) -> void:
	_particles.step_debris(dt, height_fn)
	var sc := _particles.step_sparks_begin(dt)
	sc = _loot.step_orbs(dt, sc, _particles)
	_particles.step_sparks_commit(sc)
	_loot.step_beams(dt)
	_bolts.step(dt)
	_slashes.step(dt)
	_thrusts.step(dt)
	_rings.step(dt)
