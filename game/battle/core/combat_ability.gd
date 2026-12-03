class_name CombatAbility
extends RefCounted

var ability_name: String = ""
var ability_tag: StringName = &""
var trigger_event_tag: StringName = &""
var owner_asc: CombatComponent
var is_active: bool = false
var current_event_payload: Variant = null


func can_activate() -> bool:
	return not is_active and owner_asc != null


func try_activate(payload: Variant = null) -> bool:
	if is_active or owner_asc == null:
		return false
	current_event_payload = payload
	is_active = true
	@warning_ignore("redundant_await")
	var ok: bool = await _activate_ability()
	is_active = false
	current_event_payload = null
	return ok


func _activate_ability() -> bool:
	return false


func commit_cost() -> void:
	pass


func cancel_ability() -> void:
	is_active = false
