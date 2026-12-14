class_name CombatEffectSpec
extends RefCounted

var effect_def: CombatEffectDef
var source_unit: Node
var soul_runtime: RefCounted
var trace: CombatTrace
var display_name: String = ""
var level: float = 1.0
var duration: float = 0.0
var period: float = 0.0
var skill_magnitude: float = -1.0
var crit_multiplier: float = 1.0
var calculated_deltas: Dictionary = {}
var _tags: Dictionary = {}


func _init(
		p_effect: CombatEffectDef = null,
		p_source_unit: Node = null,
		p_level: float = 1.0,
		p_trace: CombatTrace = null,
		p_soul_runtime: RefCounted = null
) -> void:
	effect_def = p_effect
	source_unit = p_source_unit
	level = p_level
	trace = p_trace
	soul_runtime = p_soul_runtime
	if p_effect != null:
		duration = p_effect.duration
		period = p_effect.period


func inject_tag(tag: StringName) -> void:
	if tag != &"":
		_tags[tag] = true


func has_tag(tag: StringName) -> bool:
	return _tags.has(tag)
