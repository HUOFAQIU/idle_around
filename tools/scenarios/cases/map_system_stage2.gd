extends ScenarioCase


func case_name() -> StringName:
	return &"map_system_stage2"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	var forest := MapCatalog.get_map(MapCatalog.FOREST_MAP_ID)
	ctx.check(forest != null, "forest_map 应已加载")
	if forest == null:
		return
	ctx.check(forest.stage_preset != null, "forest_map 应挂载 stage_preset")
	ctx.check(forest.collect_problems().is_empty(), "含 stage_preset 的 forest_map 校验应无错误")
	var eff_weather := forest.effective_weather_preset()
	ctx.check(eff_weather != null, "effective_weather_preset 应回退到 stage_preset.default_weather")

	var rain := load("res://windows/Battle/assets/weather/weather_storm_rain.tres") as WeatherPreset
	var custom_map := MapData.new()
	custom_map.content_id = &"test_stage2_map"
	custom_map.display_name = "测试舞台"
	custom_map.mob_total = 1
	var mob := MapSpawnPoolEntry.new()
	mob.monster_id = &"green_slime_monster"
	custom_map.mob_pool = [mob]
	var custom_stage := MapStagePreset.new()
	custom_stage.grass_enabled = false
	custom_stage.default_weather = rain
	custom_map.stage_preset = custom_stage
	ctx.check(custom_map.collect_problems().is_empty(), "关闭草坪的 MapStagePreset 校验应通过")
	ctx.equal(custom_map.effective_weather_preset(), rain, "未覆写 weather_preset 时应取 stage_preset.default_weather")

	var arena_scene := load("res://windows/Battle/scenes/battle_arena.tscn") as PackedScene
	ctx.check(arena_scene != null, "battle_arena.tscn 应加载成功")
	if arena_scene == null:
		return
	var arena := arena_scene.instantiate() as BattleArena
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(arena)
	await tree.process_frame

	arena.apply_map_visuals(forest)
	ctx.equal(arena.get_weather_label(), "SUN", "forest_map 应应用晴天默认预设")

	arena.apply_map_visuals(custom_map)
	ctx.equal(arena.get_weather_label(), "RAIN", "切到暴雨舞台后天气按钮应变为 RAIN")
	ctx.check(not arena.view_3d._grass_sys._mmi.visible, "关闭草坪的舞台应隐藏草坪 MultiMesh")

	arena.apply_map_visuals(null)
	ctx.equal(arena.get_weather_label(), "SUN", "切回无预设地图应重置为默认晴天，不残留暴雨")
	ctx.check(arena.view_3d._grass_sys._mmi.visible, "切回默认舞台应恢复显示草坪")

	tree.root.remove_child(arena)
	arena.free()
