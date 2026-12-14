class_name WeatherTransitionProfile
extends Resource

@export_group("Priority")
## 气象主导权重（高权重在切换时主导环境通道节奏；同权重取双方窗口均值）
@export_range(0, 10, 1) var dominance: int = 0

@export_group("Enter Windows")
## 天光、环境光与后处理入场时间窗（归一化 0..1）
@export var lighting_enter: Vector2 = Vector2(0.0, 0.85)
## 贴地雾入场时间窗（归一化 0..1）
@export var mist_enter: Vector2 = Vector2(0.05, 0.90)
## 风力与草地风速入场时间窗（归一化 0..1）
@export var wind_enter: Vector2 = Vector2(0.0, 0.80)
## 地表湿润与草地染色入场时间窗（归一化 0..1）
@export var surface_enter: Vector2 = Vector2(0.15, 1.0)
## 天气粒子入场淡入时间窗（归一化 0..1）
@export var particles_enter: Vector2 = Vector2(0.50, 1.0)

@export_group("Exit Windows")
## 天光、环境光与后处理退场时间窗（归一化 0..1）
@export var lighting_exit: Vector2 = Vector2(0.15, 0.95)
## 贴地雾退场时间窗（归一化 0..1）
@export var mist_exit: Vector2 = Vector2(0.10, 0.95)
## 风力与草地风速退场时间窗（归一化 0..1）
@export var wind_exit: Vector2 = Vector2(0.20, 0.85)
## 地表湿润与草地染色退场时间窗（归一化 0..1）
@export var surface_exit: Vector2 = Vector2(0.25, 1.0)
## 天气粒子退场淡出时间窗（归一化 0..1）
@export var particles_exit: Vector2 = Vector2(0.0, 0.42)

static var _default_instance: WeatherTransitionProfile


static func default_profile() -> WeatherTransitionProfile:
	if _default_instance == null:
		_default_instance = WeatherTransitionProfile.new()
	return _default_instance


func enter_window(channel: StringName) -> Vector2:
	match channel:
		&"lighting":
			return lighting_enter
		&"mist":
			return mist_enter
		&"wind":
			return wind_enter
		&"surface":
			return surface_enter
		&"particles":
			return particles_enter
		_:
			return Vector2(0.0, 1.0)


func exit_window(channel: StringName) -> Vector2:
	match channel:
		&"lighting":
			return lighting_exit
		&"mist":
			return mist_exit
		&"wind":
			return wind_exit
		&"surface":
			return surface_exit
		&"particles":
			return particles_exit
		_:
			return Vector2(0.0, 1.0)


static func resolve_env_window(
		from_p: WeatherTransitionProfile,
		to_p: WeatherTransitionProfile,
		channel: StringName
) -> Vector2:
	var fp := from_p if from_p != null else default_profile()
	var tp := to_p if to_p != null else default_profile()
	if tp.dominance > fp.dominance:
		return tp.enter_window(channel)
	if fp.dominance > tp.dominance:
		return fp.exit_window(channel)
	return fp.exit_window(channel).lerp(tp.enter_window(channel), 0.5)


static func eval_window(raw_t: float, window: Vector2) -> float:
	var start_t := clampf(window.x, 0.0, 1.0)
	var end_t := clampf(window.y, start_t, 1.0)
	if end_t <= start_t + 0.0001:
		return 1.0 if raw_t >= end_t else 0.0
	var x := clampf((raw_t - start_t) / (end_t - start_t), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
