class_name BattleUnit extends Node

signal died(unit: BattleUnit)
@warning_ignore("unused_signal")
signal moved(unit: BattleUnit, from_pos: Vector2, to_pos: Vector2)

enum Team { PLAYER, ENEMY }
enum AnimState { IDLE, MOVE, LANDING }
enum LifecycleState { ALIVE, DYING, DEAD, POOLED }

const SUPPRESS_STATE_LOG_TAG : StringName = &"Data.SuppressStateLog"

@export var unit_name: String = ""
@export var team: Team = Team.PLAYER
## 血量上限（在场景根节点上配置）
@export var max_health: float = 100.0
## 死亡掉落（怪物场景里配置；玩家留空）
@export var drops: Array[DropEntry] = []
## 场景配置的魂灵（怪物用；玩家场景留空，运行时从装备读取）
@export var souls: Array[SoulData] = []

## 移动速度（逻辑距离/秒）。
@export var move_speed: float = 11.0
## 逻辑碰撞半径（像素，用于单位占位与防穿模）。
@export var body_radius: float = 8.0

var battle: BattleManager
var asc: CombatComponent
var brain: BattleBrain
var monster_data: MonsterData
var level: int = 1
var tier: int = MonsterData.Tier.MOB
var is_friend: bool = false
var movement_style: int = MonsterData.MovementStyle.CHASE
var attack_ai: int = MonsterData.AttackAI.NEAREST
var ai_target: BattleUnit
var attack_range: float = 0.0
var engage_ring: int = 1
var absorbed_mob_count: int = 0
var absorbed_elite_count: int = 0
var absorbed_rarity_bonus: int = 0
var position: Vector2 = Vector2.ZERO
var move_trigger_anchor: Vector2 = Vector2.ZERO
var global_position: Vector2:
	get:
		return position
var velocity: Vector2 = Vector2.ZERO
var cached_sep: Vector2 = Vector2.ZERO
var yaw: float = 0.0
var anim_phase: float = 0.0
var swing: float = 0.0
var flash: float = 0.0
var is_moving: bool = false
var move_blend: float = 0.0
var anim_state: int = AnimState.IDLE
var hop_move_sync: bool = false
var batch_key: String = ""
var batch_id: int = -1
var visual_scale: float = 1.0
var hit_height: float = 0.6
var debris_color: Color = Color(0.55, 0.52, 0.48, 1.0)
var move_phase_scale: float = 3.8
var attack_anim_speed: float = 1.95
var flash_decay: float = 5.0
var cached_ground_y: float = 0.0
var ground_y_dirty: bool = true
var lifecycle: LifecycleState = LifecycleState.ALIVE
var is_dead: bool:
	get:
		return lifecycle == LifecycleState.DEAD or lifecycle == LifecycleState.POOLED
var is_test_spawn: bool = false
var _active_effect_count: int = 0
var _souls_loaded: bool = false
var soul_loadout: SoulLoadout

var loadout: Array[SoulRuntime]:
	get:
		if soul_loadout == null:
			return []
		return soul_loadout.runtimes


var health_attr: CombatAttr
var max_health_attr: CombatAttr
var shield_attr: CombatAttr
var move_speed_attr: CombatAttr


static func opposing_team(team_id: Team) -> Team:
	return Team.ENEMY if team_id == Team.PLAYER else Team.PLAYER


static func create_headless(p_team: Team) -> BattleUnit:
	var unit := BattleUnit.new()
	unit.team = p_team
	unit.body_radius = 6.0 if p_team == Team.PLAYER else 8.0
	unit.asc = CombatComponent.new(unit, p_team == Team.PLAYER)
	unit.brain = BattleBrain.new()
	unit.brain.unit = unit
	return unit


func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if asc != null and not asc.manual_time:
		asc.advance_time(delta)
	if brain != null and brain.is_physics_processing() and battle != null and battle.clock != null and not battle.clock.manual:
		brain.advance()


func setup_from_scene(
	p_battle: BattleManager,
	passive_effects: Array[CombatEffectDef] = []
) -> void:
	battle = p_battle
	lifecycle = LifecycleState.ALIVE

	if asc == null:
		asc = CombatComponent.new(self, team == Team.PLAYER)
	_init_attributes()
	_apply_passive_effects(passive_effects)
	battle.events.unit_asc_ready.emit(self)

	if brain == null:
		brain = BattleBrain.new()
	brain.unit = self
	if team == Team.ENEMY:
		brain.set_physics_process(false)
	if team == Team.PLAYER:
		add_soul_abilities(souls)
		_souls_loaded = true

	_connect_asc()
	sync_asc_processing()


func _init_attributes() -> void:
	max_health = floorf(max_health)
	asc.set_base_value("max_health", max_health)
	asc.set_base_value("health", max_health)

	health_attr = asc.get_attribute("health")
	max_health_attr = asc.get_attribute("max_health")
	shield_attr = asc.get_attribute("shield")
	move_speed_attr = asc.get_attribute("move_speed")
	if move_speed_attr != null:
		asc.set_base_value("move_speed", maxf(move_speed, 0.0))

	asc.add_tag(GameplayTags.Team_Player if team == Team.PLAYER else GameplayTags.Team_Enemy)


func _apply_passive_effects(effects: Array[CombatEffectDef]) -> void:
	if effects.is_empty():
		return
	var health_ratio := health_attr.current_value / maxf(max_health_attr.current_value, 0.001)
	var max_before := max_health_attr.current_value
	for effect in effects:
		if effect != null:
			asc.apply_gameplay_effect(effect, asc)
	if not is_equal_approx(max_before, max_health_attr.current_value):
		var target_health := floorf(max_health_attr.current_value * health_ratio)
		var health_delta := target_health - health_attr.current_value
		_apply_health_delta_effect(health_delta)


func _apply_health_delta_effect(health_delta: float) -> void:
	if is_zero_approx(health_delta) or asc == null:
		return
	var sync_effect := CombatEffectDef.new()
	sync_effect.policy = CombatEffectDef.Policy.INSTANT
	var modifier := CombatStatModifier.new()
	modifier.attribute_name = "health"
	modifier.operation = CombatStatModifier.Operation.ADD
	modifier.magnitude = health_delta
	sync_effect.modifiers.append(modifier)
	asc.apply_gameplay_effect(sync_effect, asc)


func on_enemy_moved(moving_unit: BattleUnit, from_cell: Vector2i, to_cell: Vector2i) -> void:
	UnitTriggerDispatcher.on_enemy_moved(self, moving_unit, from_cell, to_cell)


func _check_health_triggers(old_value: float, new_value: float) -> void:
	UnitTriggerDispatcher.check_health_triggers(self, old_value, new_value)


func notify_soul_used(used: ChargedAbility, parent_trace: CombatTrace = null) -> void:
	UnitTriggerDispatcher.notify_soul_used(self, used, parent_trace)


func notify_freeze_applied(event_target: BattleUnit, parent_trace: CombatTrace = null) -> void:
	UnitTriggerDispatcher.notify_freeze_applied(self, event_target, parent_trace)


func notify_slow_applied(parent_trace: CombatTrace = null) -> void:
	UnitTriggerDispatcher.notify_slow_applied(self, parent_trace)


func notify_sluggish_applied(event_target: BattleUnit, parent_trace: CombatTrace = null) -> void:
	UnitTriggerDispatcher.notify_sluggish_applied(self, event_target, parent_trace)



func ensure_soul_abilities_loaded() -> void:
	if _souls_loaded:
		return
	_souls_loaded = true
	if not souls.is_empty():
		add_soul_abilities(souls)


func cache_monster_visuals(data: MonsterData) -> void:
	monster_data = data
	if data == null:
		return
	body_radius = data.body_radius
	movement_style = data.movement_style
	attack_ai = data.attack_ai
	visual_scale = data.visual_scale
	hit_height = data.hit_height
	debris_color = data.debris_color
	if data.anim_config != null:
		move_phase_scale = data.anim_config.move_phase_scale
		hop_move_sync = data.anim_config.hop_move_sync
		attack_anim_speed = data.anim_config.attack_speed
		flash_decay = data.anim_config.flash_decay


func add_soul_abilities(
	soul_list: Array[SoulData],
	slots: Array[SoulSlot] = []
) -> Array[AutoCastAbility]:
	soul_loadout = SoulLoadout.new(self, soul_list, slots)
	_refresh_trigger_listeners()
	return soul_loadout.abilities


func _refresh_trigger_listeners() -> void:
	if battle == null:
		return
	for event_tag in SoulAbility.global_listener_tags():
		_sync_trigger_listener(event_tag)


func _sync_trigger_listener(event_tag: StringName) -> void:
	var enabled := soul_loadout != null and soul_loadout.has_trigger(event_tag)
	battle.set_trigger_listener(self, event_tag, enabled)


func _clear_trigger_listeners() -> void:
	if battle == null:
		return
	for event_tag in SoulAbility.global_listener_tags():
		battle.set_trigger_listener(self, event_tag, false)


func runtime_for_source_index(index: int) -> SoulRuntime:
	return soul_loadout.runtime_for_source_index(index) if soul_loadout != null else null


func unregister_soul_runtimes() -> void:
	if soul_loadout == null:
		return
	soul_loadout.clear()
	soul_loadout = null


func sync_asc_processing() -> void:
	if asc == null:
		set_physics_process(false)
		return
	if is_dead:
		set_physics_process(false)
		return
	if team == Team.PLAYER:
		set_physics_process(true)
		return
	var brain_active := brain != null and brain.is_physics_processing()
	set_physics_process(brain_active or _active_effect_count > 0)


func _connect_asc() -> void:
	asc.attribute_changed.connect(_on_attribute_changed)
	asc.effect_received.connect(_on_effect_received)
	asc.periodic_effect_ticked.connect(_on_periodic_effect_ticked)
	asc.active_effect_added.connect(_on_active_effect_added)
	asc.active_effect_removed.connect(_on_active_effect_removed)


func _on_effect_received(source_asc: CombatComponent, spec: CombatEffectSpec) -> void:
	UnitTriggerDispatcher.dispatch_from_effect_received(self, source_asc, spec)


func _on_active_effect_added(_active_effect: ActiveCombatEffect) -> void:
	_active_effect_count += 1
	sync_asc_processing()


func _on_active_effect_removed(_active_effect: ActiveCombatEffect) -> void:
	_active_effect_count = maxi(_active_effect_count - 1, 0)
	sync_asc_processing()


func compute_soul_attack_range() -> float:
	var max_r := 0.0
	for soul in souls:
		if soul != null:
			max_r = maxf(max_r, soul.max_range())
	return max_r


func distance_to_unit(other: BattleUnit) -> float:
	if other == null:
		return INF
	return position.distance_to(other.position)


func compute_soul_engage_ring() -> int:
	if monster_data != null:
		return monster_data.effective_engage_ring()
	var best_ring := 0
	for soul in souls:
		if soul != null:
			best_ring = maxi(best_ring, NineRings.mask_highest_ring(soul.use_ring_mask()))
	return best_ring if best_ring > 0 else 1


func current_ring_to(other: BattleUnit) -> int:
	if other == null:
		return NineRings.RING_COUNT
	return NineRings.unit_ring_from_origin(other.position, position, body_radius)


func engage_distance_to(other: BattleUnit) -> float:
	if other == null:
		return 0.0
	if team == Team.ENEMY and other.team == Team.PLAYER:
		return NineRings.engage_center_distance_for_ring(engage_ring, body_radius, other.body_radius)
	return body_radius + other.body_radius + (attack_range if attack_range > 0.0 else 1.5)


func is_in_attack_range(other: BattleUnit) -> bool:
	if other == null:
		return false
	if team == Team.ENEMY and other.team == Team.PLAYER:
		var ring := current_ring_to(other)
		if ring <= engage_ring:
			return true
	return distance_to_unit(other) <= engage_distance_to(other)


func is_dying() -> bool:
	return lifecycle != LifecycleState.ALIVE or (health_attr != null and health_attr.current_value <= 0.0)


func is_unit_frozen() -> bool:
	return asc != null and asc.has_tag(GameplayTags.State_Frozen)


func health_percent() -> float:
	if health_attr == null or max_health_attr == null:
		return 1.0
	return health_attr.current_value / maxf(max_health_attr.current_value, 0.001)


func get_move_speed() -> float:
	if move_speed_attr != null:
		return move_speed_attr.current_value
	return maxf(move_speed, 0.0)


func _on_attribute_changed(attribute_name: String, old_value: float, new_value: float, _spec: CombatEffectSpec) -> void:
	if attribute_name != "health":
		return
	if new_value <= 0.0:
		_queue_death()
	else:
		_check_health_triggers(old_value, new_value)


func _on_periodic_effect_ticked(active_effect: ActiveCombatEffect, spec: CombatEffectSpec) -> void:
	if spec == null or spec.effect_def == null:
		return
	if not spec.effect_def.is_periodic_status_tick() or not spec.effect_def.remove_when_zero():
		return
	var attr := asc.get_attribute(spec.effect_def.status_attribute())
	if attr != null and attr.current_value <= 0.0:
		asc.remove_active_effect(active_effect)


func _queue_death() -> void:
	if lifecycle != LifecycleState.ALIVE:
		return
	lifecycle = LifecycleState.DYING
	_die_deferred.call_deferred()


func _die_deferred() -> void:
	if lifecycle != LifecycleState.DYING:
		return
	if health_attr == null or health_attr.current_value > 0.0:
		lifecycle = LifecycleState.ALIVE
		return
	_die()


func cleanup_asc() -> void:
	_clear_trigger_listeners()
	unregister_soul_runtimes()
	if asc != null:
		asc.cleanup()


func recycle_to_pool() -> void:
	if lifecycle == LifecycleState.POOLED:
		return
	lifecycle = LifecycleState.POOLED
	cleanup_asc()
	if brain != null:
		brain.abilities.clear()
		brain.begin_charge()
		brain.set_process(false)
		brain.set_physics_process(false)
	set_physics_process(false)
	souls.clear()
	drops.clear()
	monster_data = null
	is_friend = false
	ai_target = null
	batch_key = ""
	batch_id = -1
	velocity = Vector2.ZERO
	cached_sep = Vector2.ZERO
	swing = 0.0
	flash = 0.0
	is_moving = false
	move_blend = 0.0
	anim_state = AnimState.IDLE
	ground_y_dirty = true
	_active_effect_count = 0
	_souls_loaded = false
	is_test_spawn = false
	level = 1
	tier = MonsterData.Tier.MOB
	movement_style = MonsterData.MovementStyle.CHASE


func activate_from_pool(p_battle: BattleManager) -> void:
	battle = p_battle
	lifecycle = LifecycleState.ALIVE
	_active_effect_count = 0
	_souls_loaded = false
	_reset_status_attributes()
	_init_attributes()
	if brain != null:
		brain.unit = self
		brain.set_physics_process(false)
	sync_asc_processing()


func _reset_status_attributes() -> void:
	if asc == null:
		return
	for attr_name in ["burn", "shield", "poison", "regen"]:
		asc.set_base_value(attr_name, 0.0)


func _die() -> void:
	lifecycle = LifecycleState.DEAD
	asc.add_tag(GameplayTags.State_Dead)
	if brain != null:
		brain.set_process(false)
		brain.set_physics_process(false)
	died.emit(self)
