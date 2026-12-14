extends ScenarioCase

const Save = preload("res://scripts/test_api/save.gd")


func case_name() -> StringName:
	return &"save_roundtrip"


func run(ctx: ScenarioContext) -> void:
	var result := Save.check_save_pipeline()
	for check in result["checks"]:
		ctx.check(bool(check["passed"]), "%s：%s" % [check["name"], check["detail"]])
