class_name AbilityTaskProjectile
extends RefCounted

signal projectile_landed(hit_unit: BattleUnit)
signal finished(hit_count: int)

const DEFAULT_TINT := Color(1.0, 0.85, 0.4, 1.0)

var _hit_count: int = 0
var _pending: int = 0
var _active_projectiles: Array[SoulProjectile] = []


func execute(
		caster: BattleUnit,
		targets: Array[BattleUnit],
		speed: float = SoulProjectile.DEFAULT_SPEED,
		tint: Color = DEFAULT_TINT
) -> void:
	if caster == null or caster.battle == null or targets.is_empty():
		finished.emit(0)
		return

	_hit_count = 0
	_pending = 0
	_active_projectiles.clear()

	for target in targets:
		if target == null:
			continue
		var projectile := SoulProjectile.new()
		projectile.setup(caster, target.position, speed)
		projectile.modulate = tint
		projectile.finished.connect(_on_projectile_finished)
		caster.battle.add_projectile(projectile)
		_active_projectiles.append(projectile)
		_pending += 1

	if _pending == 0:
		finished.emit(0)


func _on_projectile_finished(_projectile: SoulProjectile, hit_unit: BattleUnit) -> void:
	if hit_unit:
		_hit_count += 1
	projectile_landed.emit(hit_unit)
	_pending -= 1
	if _pending <= 0:
		_active_projectiles.clear()
		finished.emit(_hit_count)
