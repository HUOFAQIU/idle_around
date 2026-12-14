class_name WeatherCatalog
extends RefCounted

const CLEAR_WEATHER_ID: StringName = &"clear_weather"
const RAIN_WEATHER_ID: StringName = &"rain_weather"


static func get_weather(id: StringName) -> WeatherDef:
	if id == &"":
		return null
	return ModLoader.get_weather(id)


static func get_weather_ids() -> Array[StringName]:
	return ModLoader.get_weather_ids()


static func default_weather() -> WeatherDef:
	var clear := get_weather(CLEAR_WEATHER_ID)
	if clear != null:
		return clear
	var fallback := WeatherDef.new()
	fallback.content_id = CLEAR_WEATHER_ID
	fallback.display_name = "晴朗"
	fallback.short_label = "CLEAR"
	fallback.description = "晴朗平和的天气，无额外环境效果。"
	var clear_tags: Array[StringName] = [&"Weather.Clear"]
	fallback.tags = clear_tags
	fallback.visual_preset = WeatherVisualPreset.new()
	return fallback


static func resolve_map_weather_id(
		map_data: MapData,
		run_modifiers: MapRunModifiers = null
) -> StringName:
	if run_modifiers != null and run_modifiers.override_weather_id != &"":
		return run_modifiers.override_weather_id
	if map_data != null:
		var map_weather := map_data.effective_weather_id()
		if map_weather != &"":
			return map_weather
	return CLEAR_WEATHER_ID


static func collect_problems() -> Array[String]:
	var problems: Array[String] = []
	for id in get_weather_ids():
		var weather := get_weather(id)
		if weather == null:
			problems.append("天气资源打不开：%s" % id)
			continue
		problems.append_array(weather.collect_problems())
	return problems
