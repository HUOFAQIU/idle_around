extends ScenarioCase

const SAVE = preload("res://scripts/test_api/save.gd")


func case_name() -> StringName:
	return &"save_roundtrip"


func run(ctx: ScenarioContext) -> void:
	var result := SAVE.check_save_pipeline()
	for check in result["checks"]:
		ctx.check(bool(check["passed"]), "%s：%s" % [check["name"], check["detail"]])
