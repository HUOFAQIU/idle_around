class_name ActiveCombatEffect
extends RefCounted

var spec: CombatEffectSpec
var time_remaining: float = 0.0
var period_timer: float = 0.0
var stack_count: int = 1
var is_suppressed: bool = false


func _init(p_spec: CombatEffectSpec = null) -> void:
	spec = p_spec
	if p_spec != null:
		time_remaining = p_spec.duration


func get_effect_def() -> CombatEffectDef:
	return spec.effect_def if spec != null else null
