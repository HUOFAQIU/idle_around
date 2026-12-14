extends RefCounted

const Common = preload("res://scripts/test_api/common.gd")


static func get_mod_list() -> Array[Dictionary]:
	return ModLoader.get_mod_list()


static func get_mod_errors() -> Array[String]:
	return ModLoader.get_errors()


static func get_mod_warnings() -> Array[String]:
	return ModLoader.get_warnings()


static func is_builtin_mod(mod_id : StringName) -> bool:
	var mod := ModLoader.get_mod(mod_id)
	return mod != null and mod.is_builtin()


static func get_mod_content_ids(mod_id : StringName) -> Dictionary:
	var result: Dictionary = {}
	for spec in ContentKindSpec.all():
		var key := String(spec.get("key", ""))
		var kind := int(spec.get("kind", 0))
		var ids: Array[String] = []
		for entry in ModLoader.get_entries(kind):
			if entry.mod_id == mod_id:
				ids.append(String(entry.content_id))
		result[key] = ids
	return result


static func validate_core_manifest() -> Array[String]:
	return CoreContentValidator.validate()


static func get_mod_cues() -> Array[Dictionary]:
	return ModCueRegistrar.get_mod_cues()


static func is_mod_cue_registered(tag : StringName) -> bool:
	return ModCueRegistrar.is_mod_cue_registered(tag)


static func show_mod_window() -> bool:
	var window := _mod_window()
	if window == null:
		return false
	if not window.visible and not Common.show_window(window):
		return false
	window.refresh()
	return true


static func get_mod_window_state() -> Dictionary:
	var window := _mod_window()
	return {} if window == null else window.get_test_state()


static func get_mod_load_order() -> Array[StringName]:
	return ModLoader.get_load_order()


static func get_mod_order() -> Array[StringName]:
	return ModLoader.get_user_order()


static func set_mod_order(ids : Array[StringName]) -> bool:
	return ModLoader.set_mod_order(ids)


static func set_mod_enabled(mod_id : StringName, enabled : bool) -> bool:
	return ModLoader.set_mod_enabled(mod_id, enabled)


static func get_orphaned_records() -> Array[Dictionary]:
	return SaveManager.get_orphaned_records()


static func _mod_window() -> ModWindow:
	var window := Common.find_node_in_scene(ModWindow) as ModWindow
	if window != null:
		return window
	var ui := Common.find_node_in_scene(GameUI) as GameUI
	return ui.ensure_panel(&"mod") as ModWindow if ui != null else null
