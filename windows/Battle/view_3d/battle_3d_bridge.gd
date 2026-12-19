class_name Battle3DBridge
extends RefCounted

const SPARK_GOLD := Color(2.4, 1.7, 0.6)
const SPARK_BLOOD := Color(2.0, 0.65, 0.45)
const SOLDIER_SHATTER := Color(0.55, 0.68, 0.92)
const LOOT_SOUL := Color(0.55, 2.15, 1.95, 0.92)
const LOOT_GOLD := Color(2.55, 1.85, 0.45, 0.95)
const LOOT_BOSS := Color(2.20, 0.95, 2.60, 0.96)
const CLEAR_COLOR := Color(0, 0, 0, 0)
const CAST_DEFAULT := Color(0.45, 0.95, 0.88, 1.0)
const CAST_WEAPON := Color(0.55, 0.90, 1.0, 1.0)

var _battle: BattleManager
var _fx: BattleFxPool
var _sfx: BattleSfxPool
var _dmg_nums: BattleDamageNumbers
var _to_3d: Callable
var _on_enemy_killed: Callable
var _on_player_cast: Callable
var _get_cast_origin: Callable
var _on_weather_changed: Callable


func _init(
		battle: BattleManager,
		fx: BattleFxPool,
		sfx: BattleSfxPool,
		callbacks: Callbacks,
		dmg_nums: BattleDamageNumbers = null
) -> void:
	_battle = battle
	_fx = fx
	_sfx = sfx
	_to_3d = callbacks.to_3d
	_on_enemy_killed = callbacks.on_enemy_killed
	_dmg_nums = dmg_nums
	_on_player_cast = callbacks.on_player_cast
	_get_cast_origin = callbacks.get_cast_origin
	_on_weather_changed = callbacks.on_weather_changed
	if _battle == null:
		return
	_battle.events.unit_asc_ready.connect(_on_unit_asc_ready)
	_battle.events.emitted.connect(_on_event)


func _on_unit_asc_ready(unit: BattleUnit) -> void:
	if unit == null or unit.asc == null:
		return
	unit.asc.effect_received.connect(_on_effect_received.bind(unit))
	unit.asc.periodic_effect_ticked.connect(_on_periodic_effect_ticked.bind(unit))
	unit.asc.active_effect_added.connect(_on_active_effect_added.bind(unit))
	unit.died.connect(_on_unit_died)


func _on_event(event: BattleEvent) -> void:
	if event == null:
		return
	match event.category:
		BattleEvent.CATEGORY_CUE:
			_on_cue_event(event)
		BattleEvent.CATEGORY_BATTLE:
			if event.type == "drop":
				_on_drop(event)
		BattleEvent.CATEGORY_WEATHER:
			if event.type == "changed":
				_on_weather_event(event)
		BattleEvent.CATEGORY_CAST:
			if event.type == "release":
				_start_swing(event)


func _on_cue_event(event: BattleEvent) -> void:
	if event.type == "hit_cue":
		_on_hit_cue(event)
	elif event.type == "cast_fx":
		_on_cast_fx(event)


func _on_weather_event(event: BattleEvent) -> void:
	if _on_weather_changed.is_valid():
		var visual := event.fields.get("visual_preset", null) as WeatherVisualPreset
		_on_weather_changed.call(visual, bool(event.fields.get("initial", false)))


func _start_swing(event: BattleEvent) -> void:
	var actor := event.fields.get("actor_unit") as BattleUnit
	if is_instance_valid(actor) and actor.team != BattleUnit.Team.PLAYER:
		actor.swing = 1.0


func _on_hit_cue(event: BattleEvent) -> void:
	var target := event.fields.get("target_unit") as BattleUnit
	if target == null or not is_instance_valid(target):
		return
	var actor := event.fields.get("actor_unit") as BattleUnit
	_face_hit_target(actor, target)

	var tag := String(event.fields.get("cue_tag", ""))
	var cue_def := BattleCuePresets.get_def(tag)
	if cue_def == null:
		return

	var pos3: Vector3 = _to_3d.call(target.position)
	var hh := target.monster_data.hit_height if target.monster_data != null else 0.75
	var sc := target.monster_data.visual_scale if target.monster_data != null else 1.0
	var hit_pos := pos3 + Vector3(0.0, hh, 0.0)
	_play_hit_cue(event, cue_def, pos3, hit_pos, sc)


func _face_hit_target(actor: BattleUnit, target: BattleUnit) -> void:
	if actor != null and is_instance_valid(actor):
		var delta := target.position - actor.position
		if delta.length_squared() > 0.001:
			actor.yaw = atan2(delta.x, delta.y)
		if actor.team != BattleUnit.Team.PLAYER:
			actor.swing = 1.0


func _actor_origin_3d(actor: BattleUnit, fallback: Vector3) -> Vector3:
	var origin_unit := actor if actor != null and is_instance_valid(actor) else _battle.player
	return _to_3d.call(origin_unit.position) if origin_unit != null else fallback


func _spawn_slam(
		event: BattleEvent, actor: BattleUnit, cue_def: BattleCueDef, pos3: Vector3, hit_pos: Vector3
) -> void:
	if int(event.fields.get("hit_index", 0)) == 0:
		var origin3 := _actor_origin_3d(actor, pos3)
		var slam_radius := cue_def.radius
		var ring_radius := float(event.fields.get("ring_radius", 0.0))
		if cue_def.use_ring_radius and ring_radius > 0.0:
			slam_radius = maxf(ring_radius * BattleSpace.LOGIC_TO_3D_SCALE, 1.5)
		_fx.spawn_ground_slam(origin3, slam_radius, cue_def)
		_play_cue_sfx(cue_def)
	_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)


func _spawn_bolt(
		event: BattleEvent, actor: BattleUnit, cue_def: BattleCueDef, pos3: Vector3, hit_pos: Vector3
) -> void:
	var origin3 := _actor_origin_3d(actor, pos3) + Vector3(0.0, 1.15, 0.0)
	_fx.spawn_bolt(origin3, hit_pos, cue_def.color, cue_def.duration)
	_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
	if int(event.fields.get("hit_index", 0)) == 0:
		_play_cue_sfx(cue_def)


func _spawn_thrust(
		event: BattleEvent, actor: BattleUnit, cue_def: BattleCueDef, pos3: Vector3, hit_pos: Vector3
) -> void:
	if int(event.fields.get("hit_index", 0)) == 0:
		var origin3 := _actor_origin_3d(actor, pos3)
		var override_len: float = 0.0
		var ring_radius := float(event.fields.get("ring_radius", 0.0))
		if cue_def.use_ring_radius and ring_radius > 0.0:
			override_len = maxf(ring_radius * BattleSpace.LOGIC_TO_3D_SCALE, 2.8)
		_fx.spawn_trident_thrust(origin3, pos3, cue_def, override_len)
		_play_cue_sfx(cue_def)
	_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)


func _spawn_axe_throw(
		actor: BattleUnit, cue_def: BattleCueDef, hit_pos: Vector3, sc: float
) -> void:
	var is_player := (
			actor != null and is_instance_valid(actor) and actor.team == BattleUnit.Team.PLAYER
	)
	var from_pos: Vector3 = (
			_get_cast_origin.call(null)
			if is_player and _get_cast_origin.is_valid()
			else (_actor_origin_3d(actor, hit_pos) + Vector3(0.0, 0.95, 0.0))
	)
	_fx.spawn_axe_throw(from_pos, hit_pos, cue_def, clampf(sc, 0.85, 1.6))
	_play_cue_sfx(cue_def, 0.84)


func _play_hit_cue(
		event: BattleEvent, cue_def: BattleCueDef, pos3: Vector3, hit_pos: Vector3, sc: float
) -> void:
	var actor := event.fields.get("actor_unit") as BattleUnit
	match cue_def.kind:
		BattleCueDef.Kind.CLAW_SLASH:
			var dir := float(event.fields.get("direction", 1.0))
			var rad_mult := clampf(cue_def.radius / 1.2, 0.60, 1.65)
			_fx.spawn_claw_slash(hit_pos, dir, clampf(sc * 1.45 * rad_mult, 1.0, 2.4), cue_def.color)
			_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
			_play_cue_sfx(cue_def)
		BattleCueDef.Kind.AXE_THROW:
			_spawn_axe_throw(actor, cue_def, hit_pos, sc)
		BattleCueDef.Kind.GROUND_SLAM:
			_spawn_slam(event, actor, cue_def, pos3, hit_pos)
		BattleCueDef.Kind.LIGHTNING_BOLT:
			_spawn_bolt(event, actor, cue_def, pos3, hit_pos)
		BattleCueDef.Kind.TRIDENT_THRUST:
			_spawn_thrust(event, actor, cue_def, pos3, hit_pos)
		BattleCueDef.Kind.RING_PARTICLES, BattleCueDef.Kind.POISON_BUBBLES:
			if _play_cue_style(pos3, hit_pos, sc, cue_def):
				_play_cue_sfx(cue_def)


func _on_cast_fx(event: BattleEvent) -> void:
	var actor := event.fields.get("actor_unit") as BattleUnit
	if actor == null or not is_instance_valid(actor) or actor.team != BattleUnit.Team.PLAYER:
		return
	var target := _cast_target(event, actor)

	var soul := event.fields.get("soul_data") as SoulData
	var vessel := event.fields.get("vessel") as SoulVesselData
	var kind := String(event.fields.get("cast_kind", "melee"))
	var cue_tag := String(event.fields.get("cue_tag", ""))
	var raw_tint: Variant = event.fields.get("tint", CLEAR_COLOR)
	var fallback_tint := raw_tint as Color if raw_tint is Color else CLEAR_COLOR
	var tint := _resolve_cast_color(soul, cue_tag, fallback_tint)
	var is_large := _notify_player_cast(soul, kind, tint, vessel)
	var origin3: Vector3 = (
			_get_cast_origin.call(vessel)
			if _get_cast_origin.is_valid()
			else (_to_3d.call(actor.position) + Vector3(0.0, 0.95, 0.0))
	)
	var melee_target := (
			target if target != actor and not _should_skip_cast_streak(cue_tag) else null
	)
	_spawn_cast_trail(origin3, melee_target, tint, kind, is_large)


func _should_skip_cast_streak(cue_tag: String) -> bool:
	if cue_tag == "Cue.Combat.Lightning":
		return true
	if cue_tag.is_empty():
		return false
	var cue_def := BattleCuePresets.get_def(cue_tag)
	return cue_def != null and cue_def.kind == BattleCueDef.Kind.AXE_THROW


func _cast_target(event: BattleEvent, actor: BattleUnit) -> BattleUnit:
	var target := event.fields.get("target_unit") as BattleUnit
	if target == null or not is_instance_valid(target):
		target = actor
	if target != actor:
		var delta := target.position - actor.position
		if delta.length_squared() > 0.001:
			actor.yaw = atan2(delta.x, delta.y)
	return target


func _notify_player_cast(
		soul: SoulData,
		kind: String,
		tint: Color,
		vessel: SoulVesselData
) -> bool:
	var is_large := soul != null and soul.tags.has(&"Soul.tags.Large")
	var strength := 0.50 if (kind == "aoe" or is_large) else 0.36
	if _on_player_cast.is_valid():
		_on_player_cast.call(tint, strength, vessel)
	return is_large


func _spawn_cast_trail(
		origin3: Vector3,
		target: BattleUnit,
		tint: Color,
		kind: String,
		is_large: bool
) -> void:
	if kind == "melee" and target != null:
		var hh := target.monster_data.hit_height if target.monster_data != null else 0.75
		var hit_pos: Vector3 = _to_3d.call(target.position) + Vector3(0.0, hh, 0.0)
		_fx.spawn_wisp_streak(origin3, hit_pos, tint * 1.45, 0.11, 1.15 if is_large else 0.92)
	elif kind == "ranged":
		_fx.spawn_cast_motes(origin3, tint * 1.35, 3)
	else:
		_fx.spawn_cast_motes(origin3, tint * 1.35, 5 if kind == "aoe" else 4)


func _resolve_cast_color(soul: SoulData, cue_tag: String, fallback_tint: Color) -> Color:
	if fallback_tint.a > 0.05:
		return fallback_tint
	if not cue_tag.is_empty():
		var cue_def := BattleCuePresets.get_def(cue_tag)
		if cue_def != null:
			if not cue_def.color.is_equal_approx(Color.WHITE):
				return cue_def.color
			return cue_def.spark_color
	return _soul_cast_color(soul)


func _soul_cast_color(soul: SoulData) -> Color:
	if soul != null:
		if soul.tags.has(&"Soul.tags.Poison"):
			return GameColors.POISON
		if soul.tags.has(&"Soul.tags.Burn"):
			return GameColors.BURN
		if soul.tags.has(&"Soul.tags.Freeze"):
			return GameColors.FREEZE
		if soul.tags.has(&"Soul.tags.Heal"):
			return GameColors.HEAL
		if soul.tags.has(&"Soul.tags.Slow"):
			return GameColors.SLOW
		if soul.tags.has(&"Soul.tags.Haste"):
			return GameColors.HASTE
		if soul.types.has(&"Soul.types.Weapon"):
			return CAST_WEAPON
	return CAST_DEFAULT


func _play_cue_sfx(cue_def: BattleCueDef, pitch_mult: float = 1.0) -> void:
	if not cue_def.sfx_name.is_empty():
		_sfx.play(cue_def.sfx_name, cue_def.sfx_volume, pitch_mult)


func _play_cue_style(pos3: Vector3, hit_pos: Vector3, sc: float, cue_def: BattleCueDef) -> bool:
	if cue_def == null:
		return false
	if cue_def.kind == BattleCueDef.Kind.POISON_BUBBLES:
		_fx.spawn_poison(hit_pos, sc, cue_def)
		return true
	var rad := cue_def.radius * clampf(sc, 0.8, 3.5)
	_fx.spawn_ring(pos3, rad, cue_def)
	_fx.spawn_status_particles(hit_pos, cue_def.spark_count, cue_def.color, 1.9)
	return true


func _on_effect_received(
		_source_asc: CombatComponent,
		spec: CombatEffectSpec,
		unit: BattleUnit
) -> void:
	if spec == null or not is_instance_valid(unit):
		return
	var shield_delta := float(spec.calculated_deltas.get("shield", 0.0))
	var health_delta := float(spec.calculated_deltas.get("health", 0.0))
	if _handle_poison_tick(unit, spec, health_delta, shield_delta):
		return
	var pos3: Vector3 = _to_3d.call(unit.position)
	var hh := unit.monster_data.hit_height if unit.monster_data != null else 0.95
	if shield_delta > 0.0:
		_show_shield_gain(unit, pos3, hh, shield_delta)
		return
	if health_delta > 0.0:
		_show_heal(unit, pos3, hh, health_delta)
		return
	if health_delta >= 0.0 and shield_delta >= 0.0:
		return
	var dmg_total := maxf(-health_delta, 0.0) + maxf(-shield_delta, 0.0)
	if unit.team == BattleUnit.Team.ENEMY:
		_show_enemy_hit(unit, pos3, hh, dmg_total, spec)
	else:
		_show_player_hit(unit, pos3, dmg_total, spec)


func _handle_poison_tick(
		unit: BattleUnit,
		spec: CombatEffectSpec,
		health_delta: float,
		shield_delta: float
) -> bool:
	if spec.effect_def != null and spec.effect_def.kind == CombatEffectDef.Kind.POISON_TICK:
		if unit.team == BattleUnit.Team.PLAYER and (health_delta < 0.0 or shield_delta < 0.0):
			unit.flash = 0.50
			_sfx.play("clash", 0.30)
		return true
	return false


func _show_shield_gain(unit: BattleUnit, pos3: Vector3, hh: float, shield_delta: float) -> void:
	if _dmg_nums != null and CombatTelemetry.show_damage_numbers:
		_dmg_nums.spawn(
				pos3 + Vector3(0.0, hh + 0.35, 0.0),
				shield_delta,
				BattleDamageNumbers.Kind.SHIELD,
				unit.get_instance_id()
		)
	_play_cue_style(pos3, pos3 + Vector3(0.0, 0.7, 0.0), 1.0, BattleCuePresets.get_def("Cue.Status.Shield"))


func _show_heal(unit: BattleUnit, pos3: Vector3, hh: float, health_delta: float) -> void:
	if _dmg_nums != null and CombatTelemetry.show_damage_numbers:
		_dmg_nums.spawn(
				pos3 + Vector3(0.0, hh + 0.35, 0.0),
				health_delta,
				BattleDamageNumbers.Kind.HEAL,
				unit.get_instance_id()
		)
	_play_cue_style(pos3, pos3 + Vector3(0.0, 0.6, 0.0), 1.0, BattleCuePresets.get_def("Cue.Status.Heal"))


func _show_enemy_hit(
		unit: BattleUnit,
		pos3: Vector3,
		hh: float,
		dmg_total: float,
		spec: CombatEffectSpec
) -> void:
	unit.flash = 0.85
	if _dmg_nums != null and CombatTelemetry.show_damage_numbers and dmg_total > 0.0:
		var kind := (
				BattleDamageNumbers.Kind.CRIT
				if spec.has_tag(GameplayTags.Event_Combat_Critical)
				else BattleDamageNumbers.Kind.NORMAL
		)
		_dmg_nums.spawn(pos3 + Vector3(0.0, hh + 0.25, 0.0), dmg_total, kind, unit.get_instance_id())
	_fx.spawn_sparks(pos3 + Vector3(0.0, hh, 0.0), 3, SPARK_GOLD, 3.4)


func _show_player_hit(
		unit: BattleUnit,
		pos3: Vector3,
		dmg_total: float,
		spec: CombatEffectSpec
) -> void:
	unit.flash = 0.50
	if _dmg_nums != null and CombatTelemetry.show_damage_numbers and dmg_total > 0.0:
		var tint := (
				GameColors.CRIT
				if spec.has_tag(GameplayTags.Event_Combat_Critical)
				else GameColors.DAMAGE
		)
		_dmg_nums.spawn(
				pos3 + Vector3(0.0, 1.35, 0.0),
				dmg_total,
				BattleDamageNumbers.Kind.PLAYER_HURT,
				unit.get_instance_id(),
				tint
		)
	_fx.spawn_sparks(pos3 + Vector3(0.0, 0.9, 0.0), 3, SPARK_BLOOD, 3.0)
	_sfx.play("clash", 0.30)


func _on_active_effect_added(active_effect: ActiveCombatEffect, unit: BattleUnit) -> void:
	if active_effect == null or unit == null or not is_instance_valid(unit) or unit.is_dead:
		return
	var def := active_effect.get_effect_def()
	if def == null:
		return
	var pos3: Vector3 = _to_3d.call(unit.position)
	var hh := unit.monster_data.hit_height if unit.monster_data != null else 0.75
	var sc := unit.monster_data.visual_scale if unit.monster_data != null else 1.0
	_play_application_cue(def, pos3, hh, sc)


func _play_application_cue(def: CombatEffectDef, pos3: Vector3, hh: float, sc: float) -> void:
	for tag in def.application_cue_tags:
		var cue_def := BattleCuePresets.get_def(String(tag))
		if cue_def != null:
			_play_cue_style(pos3, pos3 + Vector3(0.0, hh, 0.0), sc, cue_def)
			return
	if def.granted_tags.has(GameplayTags.State_Frozen):
		_play_cue_style(pos3, pos3 + Vector3(0.0, hh, 0.0), sc, BattleCuePresets.get_def("Cue.Status.Freeze"))


func _on_periodic_effect_ticked(
		_active_effect: ActiveCombatEffect,
		spec: CombatEffectSpec,
		unit: BattleUnit
) -> void:
	if spec == null or unit == null or not is_instance_valid(unit) or unit.is_dead:
		return
	var def := spec.effect_def
	if def == null:
		return
	if def.kind == CombatEffectDef.Kind.POISON_TICK and spec.calculated_deltas.is_empty():
		return
	_spawn_periodic_number(def, spec, unit)
	var pos3: Vector3 = _to_3d.call(unit.position)
	var hh := unit.monster_data.hit_height if unit.monster_data != null else 0.75
	var hit_pos := pos3 + Vector3.UP * hh * 0.7
	_play_periodic_cue(def, spec, unit, hit_pos)


func _play_periodic_cue(
		def: CombatEffectDef,
		spec: CombatEffectSpec,
		unit: BattleUnit,
		hit_pos: Vector3
) -> void:
	var col := CLEAR_COLOR
	for tag in def.periodic_cue_tags:
		var cue_def := BattleCuePresets.get_def(String(tag))
		if cue_def != null:
			if cue_def.kind == BattleCueDef.Kind.POISON_BUBBLES:
				_fx.spawn_poison(
						hit_pos,
						unit.monster_data.visual_scale if unit.monster_data != null else 1.0,
						cue_def
				)
				return
			col = cue_def.color
			break
	if col.a <= 0.0:
		if not def.is_periodic_status_tick():
			return
		var health_delta := float(spec.calculated_deltas.get("health", 0.0))
		col = BattleCuePresets.FX_HEAL if health_delta > 0.0 else BattleCuePresets.FX_BURN
	_fx.spawn_status_particles(hit_pos, 3, col, 1.7)


func _on_unit_died(unit: BattleUnit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	if unit.team == BattleUnit.Team.ENEMY:
		if _on_enemy_killed.is_valid():
			_on_enemy_killed.call()
		var pos3: Vector3 = _to_3d.call(unit.position)
		var sc := unit.monster_data.visual_scale if unit.monster_data != null else 1.0
		var col := unit.monster_data.debris_color if unit.monster_data != null else SPARK_GOLD
		var knock := Vector3(pos3.x, 0.0, pos3.z).normalized() * 2.8
		_fx.spawn_shatter(pos3, sc, col, knock)
		_sfx.play("kill", 0.42)
	else:
		var pos3: Vector3 = _to_3d.call(unit.position)
		_fx.spawn_shatter(pos3, 1.2, SOLDIER_SHATTER, Vector3(0.0, 2.5, 0.0))
		_sfx.play("kill", 0.65)


func _spawn_periodic_number(
		def: CombatEffectDef,
		spec: CombatEffectSpec,
		unit: BattleUnit
) -> void:
	if _dmg_nums == null or not CombatTelemetry.show_damage_numbers:
		return
	var health_delta := float(spec.calculated_deltas.get("health", 0.0))
	var shield_delta := float(spec.calculated_deltas.get("shield", 0.0))
	var pos3: Vector3 = _to_3d.call(unit.position)
	var hh := unit.monster_data.hit_height if unit.monster_data != null else 0.95
	if health_delta > 0.0:
		_dmg_nums.spawn(
				pos3 + Vector3(0.0, hh + 0.3, 0.0),
				health_delta,
				BattleDamageNumbers.Kind.HEAL,
				unit.get_instance_id()
		)
		return
	var dmg := maxf(-health_delta, 0.0) + maxf(-shield_delta, 0.0)
	if dmg <= 0.0:
		return
	var kind := BattleDamageNumbers.Kind.NORMAL
	if def.kind == CombatEffectDef.Kind.POISON_TICK:
		kind = BattleDamageNumbers.Kind.POISON
	elif def.kind == CombatEffectDef.Kind.BURN_TICK:
		kind = BattleDamageNumbers.Kind.BURN
	var tint := BattleDamageNumbers.KIND_COLORS[kind]
	if unit.team == BattleUnit.Team.PLAYER and kind != BattleDamageNumbers.Kind.POISON:
		kind = BattleDamageNumbers.Kind.PLAYER_HURT
	_dmg_nums.spawn(pos3 + Vector3(0.0, hh + 0.25, 0.0), dmg, kind, unit.get_instance_id(), tint)


func _on_drop(event: BattleEvent) -> void:
	if not bool(event.fields.get("success", false)):
		return
	var pos2 := _drop_position(event)
	var pos3: Vector3 = _to_3d.call(pos2)
	var target3: Vector3 = (
			_to_3d.call(_battle.player.position)
			if _battle != null
			and _battle.player != null
			else Vector3.ZERO
	)
	var category := String(event.fields.get("category", ""))
	var rarity := int(event.fields.get("rarity", 1))
	var tier := int(event.fields.get("tier", 0))
	var importance: int = 0
	var col := LOOT_SOUL
	if tier >= int(MonsterData.Tier.BOSS) or category in ["VESSEL", "MAP"]:
		importance = 2
		col = LOOT_BOSS
	elif tier >= int(MonsterData.Tier.ELITE) or rarity >= 3:
		importance = 1
		col = LOOT_GOLD
	_fx.spawn_loot_drop(pos3, target3, col, importance)
	var vol := 0.62 if importance >= 2 else (0.48 if importance == 1 else 0.30)
	_sfx.play("loot", vol)


func _drop_position(event: BattleEvent) -> Vector2:
	var pos2 := Vector2.ZERO
	var raw_pos: Variant = event.fields.get("world_pos", null)
	if raw_pos is Array and (raw_pos as Array).size() >= 2:
		var arr := raw_pos as Array
		pos2 = Vector2(float(arr[0]), float(arr[1]))
	else:
		var actor := event.fields.get("actor_unit") as BattleUnit
		if actor != null and is_instance_valid(actor):
			pos2 = actor.position
	return pos2


class Callbacks:
	var to_3d: Callable
	var on_enemy_killed: Callable
	var on_player_cast: Callable
	var get_cast_origin: Callable
	var on_weather_changed: Callable
