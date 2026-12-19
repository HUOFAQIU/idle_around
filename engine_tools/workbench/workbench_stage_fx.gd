class_name WorkbenchStageFx
extends RefCounted

var renderer: WorkbenchStageRenderer
var pool: BattleFxPool


var _slash_dir: float = 1.0


func start_dummy_hit(restart_swing: bool) -> void:
	if restart_swing:
		if renderer.uses_player_mesh():
			renderer.player_cast_pulse = 0.48
		else:
			renderer.swing = 1.0
	renderer.dummy_flash = 0.9


func spawn_impact_preview(
		cue_def: BattleCueDef,
		origin3: Vector3,
		hit_pos: Vector3,
		subject_hh: float,
		on_subject: bool
) -> void:
	var target_pos := origin3 if on_subject else renderer.dummy_pos
	match cue_def.kind:
		BattleCueDef.Kind.CLAW_SLASH:
			_slash_dir = -_slash_dir
			var rad_mult := clampf(cue_def.radius / 1.2, 0.60, 1.65)
			pool.spawn_claw_slash(
					hit_pos,
					_slash_dir,
					clampf(renderer.current_visual_scale() * 1.45 * rad_mult, 1.0, 2.4),
					cue_def.color
			)
			pool.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
		BattleCueDef.Kind.GROUND_SLAM:
			pool.spawn_ground_slam(target_pos, cue_def.radius, cue_def)
			pool.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
		BattleCueDef.Kind.LIGHTNING_BOLT:
			_spawn_bolt_preview(cue_def, origin3, hit_pos, subject_hh, on_subject)
		BattleCueDef.Kind.TRIDENT_THRUST:
			_spawn_thrust_preview(cue_def, origin3, target_pos, hit_pos, on_subject)
		BattleCueDef.Kind.AXE_THROW:
			_spawn_axe_preview(cue_def, origin3, hit_pos, on_subject)
		BattleCueDef.Kind.POISON_BUBBLES:
			var p_scale := (
					renderer.current_visual_scale()
					if on_subject
					else renderer.dummy_visual_scale()
			)
			pool.spawn_poison(hit_pos, p_scale, cue_def)


func is_self_status(tag: String) -> bool:
	return tag == "Cue.Status.Heal" or tag == "Cue.Status.Shield"


func spawn_cast_preview(
		cue_def: BattleCueDef,
		tag: String,
		origin3: Vector3,
		hit_pos: Vector3
) -> void:
	var cast_tint := (
			cue_def.spark_color
			if cue_def.color.is_equal_approx(Color.WHITE)
			else cue_def.color
	)
	var cast_origin := renderer.current_cast_origin(origin3)
	var self_status := is_self_status(tag)
	if (
			self_status
			or cue_def.kind == BattleCueDef.Kind.GROUND_SLAM
			or cue_def.kind == BattleCueDef.Kind.LIGHTNING_BOLT
			or cue_def.kind == BattleCueDef.Kind.TRIDENT_THRUST
			or cue_def.kind == BattleCueDef.Kind.AXE_THROW
	):
		pool.spawn_cast_motes(cast_origin, cast_tint * 1.35, 4)
	else:
		pool.spawn_wisp_streak(cast_origin, hit_pos, cast_tint * 1.45, 0.12, 1.05)


func _spawn_bolt_preview(
		cue_def: BattleCueDef,
		origin3: Vector3,
		hit_pos: Vector3,
		subject_hh: float,
		on_subject: bool
) -> void:
	var cast_pos := (
			(origin3 + Vector3(0.0, maxf(subject_hh, 1.15), 0.0))
			if not on_subject
			else (renderer.dummy_pos + Vector3(0.0, 1.15, 0.0))
	)
	pool.spawn_bolt(cast_pos, hit_pos, cue_def.color, cue_def.duration)
	pool.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)


func _spawn_thrust_preview(
		cue_def: BattleCueDef,
		origin3: Vector3,
		target_pos: Vector3,
		hit_pos: Vector3,
		on_subject: bool
) -> void:
	var thrust_from := origin3 if not on_subject else renderer.dummy_pos
	var thrust_to := target_pos if not on_subject else origin3
	pool.spawn_trident_thrust(thrust_from, thrust_to, cue_def)
	pool.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)


func _spawn_axe_preview(
		cue_def: BattleCueDef,
		origin3: Vector3,
		hit_pos: Vector3,
		on_subject: bool
) -> void:
	var from_pos := (
			renderer.current_cast_origin(origin3)
			if not on_subject
			else (renderer.dummy_pos + Vector3(0.0, renderer.dummy_hit_height(), 0.0))
	)
	var sc := renderer.dummy_visual_scale() if not on_subject else renderer.current_visual_scale()
	pool.spawn_axe_throw(from_pos, hit_pos, cue_def, clampf(sc, 0.85, 1.6))


func spawn_ring_preview(
		cue_def: BattleCueDef,
		origin3: Vector3,
		target_pos: Vector3,
		use_origin: bool
) -> void:
	var ring_pos := origin3 if use_origin else target_pos
	var ring_hh := (
			renderer.current_hit_height()
			if ring_pos == origin3
			else renderer.dummy_hit_height()
	)
	var ring_hit := ring_pos + Vector3(0.0, ring_hh, 0.0)
	pool.spawn_ring(ring_pos, cue_def.radius, cue_def)
	pool.spawn_status_particles(ring_hit, cue_def.spark_count, cue_def.color, 1.9)


func first_monster_soul_cue_tag() -> String:
	if renderer.monster == null:
		return ""
	for soul in renderer.monster.soul_list():
		for cue_tag in soul.declared_cues():
			var tag := String(cue_tag)
			if not tag.is_empty() and BattleCuePresets.get_def(tag) != null:
				return tag
		var passive_tag := _passive_cue_tag(soul)
		if not passive_tag.is_empty():
			return passive_tag
	return ""


func _passive_cue_tag(soul: SoulData) -> String:
	for effect in soul.passive_effects():
		if effect == null:
			continue
		for cue_tag in effect.application_cue_tags:
			var tag := String(cue_tag)
			if not tag.is_empty() and BattleCuePresets.get_def(tag) != null:
				return tag
	return ""
