## @meta_addon: GodotGAS
## @meta_license: MIT

class_name BattleBrain
extends RefCounted

const FROZEN_TAG : StringName = ChargedAbility.FROZEN_TAG
const MAX_PENDING_ACTIVATIONS_PER_FRAME : int = 64

var unit: BattleUnit
var abilities: Array[CombatAbility] = []

var _pending_activations: Array[ChargedAbility] = []
var _pending_traces: Dictionary = {}
var _flushing : bool = false
var _units_until_work: int = 0
var _deferred_units: int = 0
var _work_dirty: bool = true
var _active: bool = true


func add_ability(ability: CombatAbility) -> void:
	_flush_deferred_units()
	ability.owner_asc = unit.asc
	unit.asc.grant_ability(ability)
	abilities.append(ability)
	var charged := ability as ChargedAbility
	if charged != null:
		charged.charge_added.connect(
			func(_s: float, _old: float, _new: float, _trace: CombatTrace) -> void:
				_mark_work_dirty()
		)
		charged.status_applied.connect(
			func(_name: String, _s: float, _trace: CombatTrace) -> void:
				_mark_work_dirty()
		)
	_work_dirty = true


func begin_charge() -> void:
	_pending_activations.clear()
	_pending_traces.clear()
	_deferred_units = 0
	_work_dirty = true
	for ability in abilities:
		var charged := ability as ChargedAbility
		if charged:
			charged.reset_charge()
			charged.reset_activation_lock()


func request_activation(ability: ChargedAbility, trace: CombatTrace = null) -> void:
	if ability == null or not abilities.has(ability):
		return
	if unit == null or not is_instance_valid(unit) or unit.is_dead:
		return
	if unit.battle == null or not is_instance_valid(unit.battle) or not unit.battle.is_running:
		return
	if not ability.is_ready() or ability.is_frozen() or ability.is_active:
		return
	if not ability.can_activate_now():
		return
	if _pending_activations.has(ability):
		return
	_pending_activations.append(ability)
	_work_dirty = true
	if unit != null and unit.battle != null:
		unit.battle.mark_brain_dirty(self)
	if CombatTelemetry.is_unit_detailed(unit):
		for runtime in unit.loadout:
			if runtime != null and runtime.ability == ability:
				unit.battle.events.emit_event(BattleEvent.CATEGORY_SOUL, "pending", {
					"actor_unit": unit,
					"soul": runtime.display_name(),
					"ability": ability.ability_name,
					"trace": trace,
				}, BattleEvent.IMPORTANCE_DETAIL)
				break
	if trace != null:
		_pending_traces[ability.get_instance_id()] = trace


func flush_pending_activations() -> void:
	if _pending_activations.is_empty() or _flushing:
		return
	if unit == null or not is_instance_valid(unit) or unit.is_dead:
		_pending_activations.clear()
		_pending_traces.clear()
		return
	if unit.battle == null or not is_instance_valid(unit.battle) or not unit.battle.is_running:
		_pending_activations.clear()
		_pending_traces.clear()
		return
	if unit.team == BattleUnit.Team.ENEMY and unit.battle.player != null:
		if not unit.is_in_attack_range(unit.battle.player):
			_pending_activations.clear()
			_pending_traces.clear()
			return
	if unit.is_friend and unit.attack_ai != MonsterData.AttackAI.SUPPORT_PLAYER:
		var target := unit.ai_target
		if (
				target == null
				or not is_instance_valid(target)
				or target.is_dead
				or not unit.is_in_attack_range(target)
		):
			_pending_activations.clear()
			_pending_traces.clear()
			return
	if unit.asc == null or unit.asc.has_tag(FROZEN_TAG):
		_pending_activations.clear()
		_pending_traces.clear()
		return

	_flushing = true
	var guard: int = 0
	while not _pending_activations.is_empty():
		guard += 1
		if guard > MAX_PENDING_ACTIVATIONS_PER_FRAME:
			push_warning("BattleBrain：单帧待释放队列超过上限，丢弃剩余请求")
			_pending_activations.clear()
			_pending_traces.clear()
			break
		var ability: ChargedAbility = _pending_activations.pop_front()
		var trace: CombatTrace = (
				_pending_traces.get(ability.get_instance_id())
				if ability != null
				else null
		)
		if ability != null:
			_pending_traces.erase(ability.get_instance_id())
		if ability == null or not is_instance_valid(ability):
			continue
		if ability.is_frozen() or ability.is_active or not ability.is_ready():
			continue
		if not ability.can_activate_now():
			continue
		if not unit.asc.can_activate_ability(ability):
			if CombatTelemetry.is_unit_detailed(unit):
				unit.battle.events.emit_event(BattleEvent.CATEGORY_SOUL, "flush_skip", {
					"actor_unit": unit,
					"ability": ability.ability_name,
					"detail": "ASC 门卫拒绝",
					"trace": trace,
				}, BattleEvent.IMPORTANCE_DETAIL)
			continue
		@warning_ignore("missing_await")
		ability.try_activate(trace)
	_flushing = false


func is_physics_processing() -> bool:
	return _active


func set_physics_process(enabled: bool) -> void:
	_active = enabled


func set_process(_enabled: bool) -> void:
	pass


func advance() -> void:
	if unit == null or unit.is_dead or unit.battle == null or not unit.battle.is_running:
		return
	var is_enemy := unit.team == BattleUnit.Team.ENEMY
	if is_enemy and unit.battle.player != null:
		if not unit.is_in_attack_range(unit.battle.player):
			_flush_deferred_units()
			_work_dirty = true
			return

	var frozen := unit.asc.has_tag(FROZEN_TAG)
	if frozen:
		# why: 冻结前攒下的刻必须补投，否则冻结会吞掉整段冷却进度
		_flush_deferred_units()
		_work_dirty = true
	var base_units := int(round(
			float(ChargedAbility.UNITS_PER_SECOND) * unit.battle.tick_seconds()
	))

	# why: 无可推进内容时按刻攒账，到点或状态变化时用补投一次追平，语义与逐帧推进一致
	if is_enemy and not frozen and not _work_dirty and _units_until_work > base_units:
		_units_until_work -= base_units
		_deferred_units += base_units
		return

	base_units += _deferred_units
	_deferred_units = 0

	for ability in abilities:
		var charged := ability as ChargedAbility
		if charged == null:
			continue
		charged.advance_activation_lock(base_units)
		if not frozen and not charged.is_frozen():
			charged.advance_charge(base_units)
		charged.advance_status(base_units)

	if frozen:
		return

	for ability in abilities:
		if unit.is_dead or unit.battle == null or not unit.battle.is_running:
			_work_dirty = true
			return
		var charged := ability as ChargedAbility
		if charged != null and (
				charged.is_frozen()
				or not charged.is_ready()
				or not charged.can_activate_now()
		):
			continue
		var auto_cast := ability as AutoCastAbility
		if auto_cast != null and not auto_cast.has_valid_ring_target():
			auto_cast.spin_empty()
			continue
		if unit.asc.can_activate_ability(ability):
			@warning_ignore("missing_await")
			ability.try_activate()

	flush_pending_activations()
	_work_dirty = false
	_units_until_work = _compute_units_until_work()


func _compute_units_until_work() -> int:
	if unit.team != BattleUnit.Team.ENEMY:
		return 0
	var best := 0x7FFFFFFF
	for ability in abilities:
		var charged := ability as ChargedAbility
		if charged == null:
			return 0
		var units := charged.units_until_work()
		if units <= 0:
			return 0
		best = mini(best, units)
	return 0 if best == 0x7FFFFFFF else best


func _flush_deferred_units() -> void:
	if _deferred_units <= 0:
		return
	var units := _deferred_units
	_deferred_units = 0
	# why: 冻结期间不攒刻（units_until_work 返回 0），补投的刻都属于可充能期
	for ability in abilities:
		var charged := ability as ChargedAbility
		if charged == null:
			continue
		charged.advance_activation_lock(units)
		charged.advance_charge(units)
		charged.advance_status(units)


func mark_dirty() -> void:
	_mark_work_dirty()


func _mark_work_dirty() -> void:
	_flush_deferred_units()
	_work_dirty = true
