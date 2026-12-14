extends SceneTree

const CoreContentValidatorScript := preload("res://scripts/mod/core_content_validator.gd")


func _init() -> void:
	var errors: Array[String] = CoreContentValidatorScript.validate()
	if errors.is_empty():
		print("core manifest 校验通过。")
		quit(0)
		return
	for message in errors:
		printerr("core manifest: " + message)
	quit(1)
