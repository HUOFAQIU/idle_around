class_name Battle3DBridge
extends RefCounted

const SPARK_GOLD := Color(2.4, 1.7, 0.6)
const SPARK_BLOOD := Color(2.0, 0.65, 0.45)
const SOLDIER_SHATTER := Color(0.55, 0.68, 0.92)
const LOOT_SOUL := Color(0.55, 2.15, 1.95, 0.92)
const LOOT_GOLD := Color(2.55, 1.85, 0.45, 0.95)
const LOOT_BOSS := Color(2.20, 0.95, 2.60, 0.96)
const CLEAR_COLOR := Color(0, 0, 0, 0)
const PURE_WHITE := Color(1.0, 1.0, 1.0, 1.0)
const CAST_DEFAULT := Color(0.45, 0.95, 0.88, 1.0)
const CAST_POISON := Color(0.36, 0.98, 0.46, 1.0)
const CAST_BURN := Color(1.0, 0.56, 0.22, 1.0)
const CAST_FREEZE := Color(0.45, 0.86, 1.0, 1.0)
const CAST_HEAL := Color(0.42, 0.98, 0.62, 1.0)
const CAST_SLOW := Color(0.68, 0.62, 1.0, 1.0)
const CAST_HASTE := Color(1.0, 0.86, 0.36, 1.0)
const CAST_WEAPON := Color(0.55, 0.90, 1.0, 1.0)

const MAX_PLAYER_HIT_FX_PER_FRAME: int = 2
const MAX_ENEMY_HIT_FX_PER_FRAME: int = 8
const MAX_STATUS_FX_PER_FRAME: int = 10
const MAX_KILL_FX_PER_FRAME: int = 8
const MAX_KILL_SFX_PER_FRAME: int = 3
const MAX_LOOT_FX_PER_FRAME: int = 6
const MAX_CAST_STREAKS_PER_FRAME: int = 3

var _battle: BattleManager
var _fx: BattleFxPool
var _sfx: BattleSfxPool
var _dmg_nums: BattleDamageNumbers
var _to_3d: Callable
var _add_shake: Callable
var _on_enemy_killed: Callable
var _on_player_cast: Callable
var _get_cast_origin: Callable
var _fx_frame: int = -1
var _player_hit_fx_count: int = 0
var _enemy_hit_fx_count: int = 0
var _kill_fx_count: int = 0
var _kill_sfx_count: int = 0
var _loot_fx_count: int = 0
var _cast_streak_count: int = 0
var _cast_fx_keys: Dictionary = {}
var _cue_budget_counts: Dictionary = {}


func _init(
	battle: BattleManager,
	fx: BattleFxPool,
	sfx: BattleSfxPool,
	to_3d: Callable,
	add_shake: Callable,
	on_enemy_killed: Callable,
	dmg_nums: BattleDamageNumbers = null,
	on_player_cast: Callable = Callable(),
	get_cast_origin: Callable = Callable()
) -> void:
	_battle = battle
	_fx = fx
	_sfx = sfx
	_to_3d = to_3d
	_add_shake = add_shake
	_on_enemy_killed = on_enemy_killed
	_dmg_nums = dmg_nums
	_on_player_cast = on_player_cast
	_get_cast_origin = get_cast_origin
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
	if event.category == BattleEvent.CATEGORY_CUE and event.type == "hit_cue":
		_on_hit_cue(event)
	elif event.category == BattleEvent.CATEGORY_CUE and event.type == "cast_fx":
		_on_cast_fx(event)
	elif event.category == BattleEvent.CATEGORY_BATTLE and event.type == "drop":
		_on_drop(event)
	elif event.category == BattleEvent.CATEGORY_CAST and event.type == "release":
		var actor := event.fields.get("actor_unit") as BattleUnit
		if actor != null and is_instance_valid(actor) and actor.team != BattleUnit.Team.PLAYER:
			actor.swing = 1.0


func _on_hit_cue(event: BattleEvent) -> void:
	var target := event.fields.get("target_unit") as BattleUnit
	if target == null or not is_instance_valid(target):
		return
	var actor := event.fields.get("actor_unit") as BattleUnit
	if actor != null and is_instance_valid(actor):
		var delta := target.position - actor.position
		if delta.length_squared() > 0.001:
			actor.yaw = atan2(delta.x, delta.y)
		if actor.team != BattleUnit.Team.PLAYER:
			actor.swing = 1.0

	var tag := String(event.fields.get("cue_tag", ""))
	var cue_def := BattleCuePresets.get_def(tag)
	if cue_def == null:
		return

	var pos3: Vector3 = _to_3d.call(target.position)
	var hh := target.monster_data.hit_height if target.monster_data != null else 0.75
	var sc := target.monster_data.visual_scale if target.monster_data != null else 1.0
	var hit_pos := pos3 + Vector3(0.0, hh, 0.0)

	match cue_def.kind:
		BattleCueDef.Kind.CLAW_SLASH:
			var dir := float(event.fields.get("direction", 1.0))
			var rad_mult := clampf(cue_def.radius / 1.2, 0.60, 1.65)
			_fx.spawn_claw_slash(hit_pos, dir, clampf(sc * 1.45 * rad_mult, 1.0, 2.4), cue_def.color)
			_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
			_play_cue_sfx(cue_def)
		BattleCueDef.Kind.GROUND_SLAM:
			if _consume_budget(cue_def.budget_group, cue_def.budget_max):
				var origin_unit := actor if actor != null and is_instance_valid(actor) else _battle.player
				var origin3: Vector3 = _to_3d.call(origin_unit.position) if origin_unit != null else pos3
				var slam_radius := cue_def.radius
				var ring_radius := float(event.fields.get("ring_radius", 0.0))
				if cue_def.use_ring_radius and ring_radius > 0.0:
					slam_radius = maxf(ring_radius * BattleSim.LOGIC_TO_3D_SCALE, 1.5)
				_fx.spawn_ground_slam(origin3, slam_radius)
				_trigger_cue_shake(cue_def)
				_play_cue_sfx(cue_def)
			var spark_group := cue_def.spark_budget_group if not cue_def.spark_budget_group.is_empty() else "status"
			if _consume_budget(spark_group, cue_def.spark_budget_max):
				_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
		BattleCueDef.Kind.LIGHTNING_BOLT:
			if _consume_budget(cue_def.budget_group, cue_def.budget_max):
				var origin_unit := actor if actor != null and is_instance_valid(actor) else _battle.player
				var origin3: Vector3 = (_to_3d.call(origin_unit.position) if origin_unit != null else pos3) + Vector3(0.0, 1.15, 0.0)
				_fx.spawn_bolt(origin3, hit_pos, cue_def.color, cue_def.duration)
				_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
				if int(_cue_budget_counts.get(cue_def.budget_group, 0)) == 1:
					_trigger_cue_shake(cue_def)
					_play_cue_sfx(cue_def)
		BattleCueDef.Kind.TRIDENT_THRUST:
			if _consume_budget(cue_def.budget_group, cue_def.budget_max):
				var origin_unit := actor if actor != null and is_instance_valid(actor) else _battle.player
				var origin3: Vector3 = _to_3d.call(origin_unit.position) if origin_unit != null else pos3
				var override_len := 0.0
				var ring_radius := float(event.fields.get("ring_radius", 0.0))
				if cue_def.use_ring_radius and ring_radius > 0.0:
					override_len = maxf(ring_radius * BattleSim.LOGIC_TO_3D_SCALE, 2.8)
				_fx.spawn_trident_thrust(origin3, pos3, cue_def.radius, cue_def.color, cue_def.duration, override_len)
				_trigger_cue_shake(cue_def)
				_play_cue_sfx(cue_def)
			var spark_group := cue_def.spark_budget_group if not cue_def.spark_budget_group.is_empty() else "status"
			if _consume_budget(spark_group, cue_def.spark_budget_max):
				_fx.spawn_sparks(hit_pos, cue_def.spark_count, cue_def.spark_color, cue_def.spark_speed)
		BattleCueDef.Kind.RING_PARTICLES:
			if _play_cue_style(pos3, hit_pos, sc, cue_def):
				_play_cue_sfx(cue_def)


func _on_cast_fx(event: BattleEvent) -> void:
	var actor := event.fields.get("actor_unit") as BattleUnit
	if actor == null or not is_instance_valid(actor) or actor.team != BattleUnit.Team.PLAYER:
		return
	var target := event.fields.get("target_unit") as BattleUnit
	if target == null or not is_instance_valid(target):
		target = actor
	if target != actor:
		var delta := target.position - actor.position
		if delta.length_squared() > 0.001:
			actor.yaw = atan2(delta.x, delta.y)

	_reset_frame_fx_budget()
	var soul := event.fields.get("soul_data") as SoulData
	var key := soul.get_instance_id() if soul != null else 0
	if _cast_fx_keys.has(key):
		return
	_cast_fx_keys[key] = true

	var vessel := event.fields.get("vessel") as SoulVesselData
	var kind := String(event.fields.get("cast_kind", "melee"))
	var cue_tag := String(event.fields.get("cue_tag", ""))
	var raw_tint: Variant = event.fields.get("tint", CLEAR_COLOR)
	var fallback_tint := raw_tint as Color if raw_tint is Color else CLEAR_COLOR
	var tint := _resolve_cast_color(soul, cue_tag, fallback_tint)
	var is_large := soul != null and soul.tags.has(&"Soul.tags.Large")
	var strength := 0.50 if (kind == "aoe" or is_large) else 0.36
	if _on_player_cast.is_valid():
		_on_player_cast.call(tint, strength, vessel)

	var origin3: Vector3 = (
		_get_cast_origin.call(vessel)
		if _get_cast_origin.is_valid()
		else (_to_3d.call(actor.position) + Vector3(0.0, 0.95, 0.0))
	)
	if kind == "melee" and target != actor and cue_tag != "Cue.Combat.Lightning":
		if _cast_streak_count < MAX_CAST_STREAKS_PER_FRAME:
			_cast_streak_count += 1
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
			if not cue_def.color.is_equal_approx(PURE_WHITE):
				return cue_def.color
			return cue_def.spark_color
	if soul != null:
		if soul.tags.has(&"Soul.tags.Poison"):
			return CAST_POISON
		if soul.tags.has(&"Soul.tags.Burn"):
			return CAST_BURN
		if soul.tags.has(&"Soul.tags.Freeze"):
			return CAST_FREEZE
		if soul.tags.has(&"Soul.tags.Heal"):
			return CAST_HEAL
		if soul.tags.has(&"Soul.tags.Slow"):
			return CAST_SLOW
		if soul.tags.has(&"Soul.tags.Haste"):
			return CAST_HASTE
		if soul.types.has(&"Soul.types.Weapon"):
			return CAST_WEAPON
	return CAST_DEFAULT


func _play_cue_sfx(cue_def: BattleCueDef) -> void:
	if not cue_def.sfx_name.is_empty():
		_sfx.play(cue_def.sfx_name, cue_def.sfx_volume)


func _trigger_cue_shake(cue_def: BattleCueDef) -> void:
	if cue_def.shake_amount > 0.0 and _add_shake.is_valid():
		_add_shake.call(cue_def.shake_amount, cue_def.shake_cap)


func _consume_budget(group: String, max_count: int) -> bool:
	_reset_frame_fx_budget()
	var key := group if not group.is_empty() else "default"
	var used := int(_cue_budget_counts.get(key, 0))
	if used >= max_count:
		return false
	_cue_budget_counts[key] = used + 1
	return true


func _play_cue_style(pos3: Vector3, hit_pos: Vector3, sc: float, cue_def: BattleCueDef) -> bool:
	if cue_def == null:
		return false
	if not _consume_budget(cue_def.budget_group, cue_def.budget_max):
		return false
	var rad := cue_def.radius * clampf(sc, 0.8, 3.5)
	_fx.spawn_ring(pos3, cue_def.color, rad, cue_def.duration, 0.16, cue_def.rise)
	_fx.spawn_status_particles(hit_pos, cue_def.spark_count, cue_def.color, 1.9)
	return true


func _reset_frame_fx_budget() -> void:
	var frame := Engine.get_physics_frames()
	if frame != _fx_frame:
		_fx_frame = frame
		_player_hit_fx_count = 0
		_enemy_hit_fx_count = 0
		_kill_fx_count = 0
		_kill_sfx_count = 0
		_loot_fx_count = 0
		_cast_streak_count = 0
		_cast_fx_keys.clear()
		_cue_budget_counts.clear()


func _on_effect_received(_source_asc: CombatComponent, spec: CombatEffectSpec, unit: BattleUnit) -> void:
	if spec == null or unit == null or not is_instance_valid(unit):
		return
	_reset_frame_fx_budget()
	var shield_delta := float(spec.calculated_deltas.get("shield", 0.0))
	var health_delta := float(spec.calculated_deltas.get("health", 0.0))
	var pos3: Vector3 = _to_3d.call(unit.position)
	var hh := unit.monster_data.hit_height if unit.monster_data != null else 0.95
	if shield_delta > 0.0:
		if _dmg_nums != null and CombatTelemetry.show_damage_numbers:
			_dmg_nums.spawn(pos3 + Vector3(0.0, hh + 0.35, 0.0), shield_delta, BattleDamageNumbers.Kind.SHIELD, unit.get_instance_id())
		_play_cue_style(pos3, pos3 + Vector3(0.0, 0.7, 0.0), 1.0, BattleCuePresets.get_def("Cue.Status.Shield"))
		return
	if health_delta > 0.0:
		if _dmg_nums != null and CombatTelemetry.show_damage_numbers:
			_dmg_nums.spawn(pos3 + Vector3(0.0, hh + 0.35, 0.0), health_delta, BattleDamageNumbers.Kind.HEAL, unit.get_instance_id())
		_play_cue_style(pos3, pos3 + Vector3(0.0, 0.6, 0.0), 1.0, BattleCuePresets.get_def("Cue.Status.Heal"))
		return
	if health_delta >= 0.0 and shield_delta >= 0.0:
		return
	var dmg_total := maxf(-health_delta, 0.0) + maxf(-shield_delta, 0.0)
	if unit.team == BattleUnit.Team.ENEMY:
		unit.flash = 0.85
		if _dmg_nums != null and CombatTelemetry.show_damage_numbers and dmg_total > 0.0:
			var kind := BattleDamageNumbers.Kind.CRIT if spec.has_tag(GameplayTags.Event_Combat_Critical) else BattleDamageNumbers.Kind.NORMAL
			_dmg_nums.spawn(pos3 + Vector3(0.0, hh + 0.25, 0.0), dmg_total, kind, unit.get_instance_id())
		if _enemy_hit_fx_count >= MAX_ENEMY_HIT_FX_PER_FRAME:
			return
		_enemy_hit_fx_count += 1
		_fx.spawn_sparks(pos3 + Vector3(0.0, hh, 0.0), 3, SPARK_GOLD, 3.4)
	else:
		unit.flash = 0.50
		if _dmg_nums != null and CombatTelemetry.show_damage_numbers and dmg_total > 0.0:
			_dmg_nums.spawn(pos3 + Vector3(0.0, 1.35, 0.0), dmg_total, BattleDamageNumbers.Kind.PLAYER_HURT, unit.get_instance_id())
		if _player_hit_fx_count >= MAX_PLAYER_HIT_FX_PER_FRAME:
			return
		_player_hit_fx_count += 1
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
	for tag in def.application_cue_tags:
		var cue_def := BattleCuePresets.get_def(String(tag))
		if cue_def != null:
			_play_cue_style(pos3, pos3 + Vector3(0.0, hh, 0.0), sc, cue_def)
			return
	if def.granted_tags.has(GameplayTags.State_Frozen):
		_play_cue_style(pos3, pos3 + Vector3(0.0, hh, 0.0), sc, BattleCuePresets.get_def("Cue.Status.Freeze"))


func _on_periodic_effect_ticked(_active_effect: ActiveCombatEffect, spec: CombatEffectSpec, unit: BattleUnit) -> void:
	if spec == null or unit == null or not is_instance_valid(unit) or unit.is_dead:
		return
	var def := spec.effect_def
	if def == null:
		return
	_spawn_periodic_number(def, spec, unit)
	var col := CLEAR_COLOR
	for tag in def.periodic_cue_tags:
		var cue_def := BattleCuePresets.get_def(String(tag))
		if cue_def != null:
			col = cue_def.color
			break
	if col.a <= 0.0:
		if not def.is_periodic_status_tick():
			return
		var health_delta := float(spec.calculated_deltas.get("health", 0.0))
		col = BattleCuePresets.FX_HEAL if health_delta > 0.0 else BattleCuePresets.FX_BURN
	if not _consume_budget("status", MAX_STATUS_FX_PER_FRAME):
		return
	var pos3: Vector3 = _to_3d.call(unit.position)
	var hh := unit.monster_data.hit_height if unit.monster_data != null else 0.75
	_fx.spawn_status_particles(pos3 + Vector3(0.0, hh * 0.7, 0.0), 3, col, 1.7)


func _on_unit_died(unit: BattleUnit) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	_reset_frame_fx_budget()
	if unit.team == BattleUnit.Team.ENEMY:
		if _on_enemy_killed.is_valid():
			_on_enemy_killed.call()
		if _kill_fx_count < MAX_KILL_FX_PER_FRAME:
			_kill_fx_count += 1
			var pos3: Vector3 = _to_3d.call(unit.position)
			var sc := unit.monster_data.visual_scale if unit.monster_data != null else 1.0
			var col := unit.monster_data.debris_color if unit.monster_data != null else SPARK_GOLD
			var knock := Vector3(pos3.x, 0.0, pos3.z).normalized() * 2.8
			_fx.spawn_shatter(pos3, sc, col, knock)
		if _kill_sfx_count < MAX_KILL_SFX_PER_FRAME:
			_kill_sfx_count += 1
			_sfx.play("kill", 0.42)
			if _add_shake.is_valid():
				_add_shake.call(0.07, 0.40)
	else:
		var pos3: Vector3 = _to_3d.call(unit.position)
		_fx.spawn_shatter(pos3, 1.2, SOLDIER_SHATTER, Vector3(0.0, 2.5, 0.0))
		_sfx.play("kill", 0.65)
		if _add_shake.is_valid():
			_add_shake.call(0.55, 0.55)


func _spawn_periodic_number(def: CombatEffectDef, spec: CombatEffectSpec, unit: BattleUnit) -> void:
	if _dmg_nums == null or not CombatTelemetry.show_damage_numbers:
		return
	var health_delta := float(spec.calculated_deltas.get("health", 0.0))
	var shield_delta := float(spec.calculated_deltas.get("shield", 0.0))
	var pos3: Vector3 = _to_3d.call(unit.position)
	var hh := unit.monster_data.hit_height if unit.monster_data != null else 0.95
	if health_delta > 0.0:
		_dmg_nums.spawn(pos3 + Vector3(0.0, hh + 0.3, 0.0), health_delta, BattleDamageNumbers.Kind.HEAL, unit.get_instance_id())
		return
	var dmg := maxf(-health_delta, 0.0) + maxf(-shield_delta, 0.0)
	if dmg <= 0.0:
		return
	var kind := BattleDamageNumbers.Kind.BURN
	if def.granted_tags.has(GameplayTags.State_Poisoned):
		kind = BattleDamageNumbers.Kind.POISON
	elif unit.team == BattleUnit.Team.PLAYER:
		kind = BattleDamageNumbers.Kind.PLAYER_HURT
	_dmg_nums.spawn(pos3 + Vector3(0.0, hh + 0.25, 0.0), dmg, kind, unit.get_instance_id())


func _on_drop(event: BattleEvent) -> void:
	if not bool(event.fields.get("success", false)):
		return
	_reset_frame_fx_budget()
	if _loot_fx_count >= MAX_LOOT_FX_PER_FRAME:
		return
	_loot_fx_count += 1
	var pos2 := Vector2.ZERO
	var raw_pos: Variant = event.fields.get("world_pos", null)
	if raw_pos is Array and (raw_pos as Array).size() >= 2:
		var arr := raw_pos as Array
		pos2 = Vector2(float(arr[0]), float(arr[1]))
	else:
		var actor := event.fields.get("actor_unit") as BattleUnit
		if actor != null and is_instance_valid(actor):
			pos2 = actor.position
	var pos3: Vector3 = _to_3d.call(pos2)
	var target3: Vector3 = _to_3d.call(_battle.player.position) if _battle != null and _battle.player != null else Vector3.ZERO
	var category := String(event.fields.get("category", ""))
	var rarity := int(event.fields.get("rarity", 1))
	var tier := int(event.fields.get("tier", 0))
	var importance := 0
	var col := LOOT_SOUL
	if tier >= int(MonsterData.Tier.BOSS) or category == "VESSEL" or category == "MAP":
		importance = 2
		col = LOOT_BOSS
	elif tier >= int(MonsterData.Tier.ELITE) or rarity >= 3:
		importance = 1
		col = LOOT_GOLD
	_fx.spawn_loot_drop(pos3, target3, col, importance)
	var vol := 0.62 if importance >= 2 else (0.48 if importance == 1 else 0.30)
	_sfx.play("loot", vol)
