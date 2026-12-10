class_name WeatherVisualPreset
extends Resource

@export_group("Transition & Audio")
## 战斗内切换到此天气视觉时的平滑过渡时长（秒）
@export_range(0.0, 5.0, 0.05) var transition_seconds: float = 1.2
## 声明式多通道过渡轨道配置（控制光/雾/风/地表/粒子各自的入场与退场时间窗）
@export var transition_profile: WeatherTransitionProfile
## 可选环境音效名
@export var ambient_sfx: String = ""

@export_group("Lighting")
## 主方向光（太阳/天光）颜色
@export var sun_color: Color = Color(1.0, 0.91, 0.72, 1.0)
## 主方向光强度
@export_range(0.0, 4.0, 0.05) var sun_energy: float = 1.80
## 天空辅助补光颜色（照亮暗面）
@export var fill_color: Color = Color(0.58, 0.80, 1.0, 1.0)
## 天空辅助补光强度
@export_range(0.0, 3.0, 0.05) var fill_energy: float = 0.56
## 全局环境光颜色
@export var ambient_color: Color = Color(0.66, 0.74, 0.66, 1.0)
## 全局环境光强度
@export_range(0.0, 2.0, 0.02) var ambient_energy: float = 0.58
## 场景最远处的背景底色
@export var background_color: Color = Color(0.14, 0.22, 0.16, 1.0)

@export_group("Mist")
## 贴地流动雾的基础颜色
@export var mist_color: Color = Color(0.52, 0.58, 0.46, 1.0)
## 雾层起始基准高度（世界坐标 Y）
@export_range(-2.0, 3.0, 0.05) var mist_base_y: float = -0.25
## 雾层随高度衰减的厚度（越大雾越高）
@export_range(0.1, 3.0, 0.05) var mist_scale_h: float = 0.45
## 贴地雾整体浓度
@export_range(0.0, 2.0, 0.02) var mist_density: float = 0.72
## 雾层最终亮度增益
@export_range(0.0, 0.5, 0.005) var mist_gain: float = 0.065

@export_group("Surface & Grass & Wind")
## 泥土与石块的湿润程度（0 干燥，1 湿润变深并泛微反光）
@export_range(0.0, 1.0, 0.05) var ground_wetness: float = 0.0
## 场景风力基准强度（驱动地表与植物摆动）
@export_range(0.0, 5.0, 0.05) var wind_strength: float = 1.1
## 草坪风速倍率
@export_range(0.0, 4.0, 0.05) var grass_wind_mult: float = 1.0
## 草坪天气染色目标色
@export var grass_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
## 草坪天气染色混合权重（0 不染色，1 完全按 grass_tint 调制）
@export_range(0.0, 1.0, 0.02) var grass_tint_amount: float = 0.0
## 草坪粗糙度（晴天 0.92，雨天湿润约 0.50）
@export_range(0.1, 1.0, 0.02) var grass_roughness: float = 0.92

@export_group("Post Process")
## 画面整体曝光亮度
@export_range(0.4, 1.6, 0.02) var exposure: float = 0.96
## 画面整体色彩饱和度
@export_range(0.2, 1.6, 0.02) var saturation: float = 0.90
## 屏幕四周暗角强度（0 无暗角）
@export_range(0.0, 1.0, 0.02) var vignette: float = 0.34
## 画面暗部阴影色调抬升（R/G/B 偏移）
@export var shadow_lift: Vector3 = Vector3(0.022, 0.024, 0.018)
## 后处理 sRGB 色阶黑场（0~255，对应 Screenshot Tuner Black point）
@export_range(0.0, 128.0, 1.0) var levels_black: float = 0.0
## 后处理 sRGB 色阶白场（0~255，对应 Screenshot Tuner White point）
@export_range(128.0, 255.0, 1.0) var levels_white: float = 255.0
## 后处理 sRGB 色阶伽马（1.0 不变，对应 Screenshot Tuner Gamma）
@export_range(0.2, 3.0, 0.01) var levels_gamma: float = 1.0

@export_group("Lightning")
## 是否允许在此天气下触发随机雷电闪光
@export var allow_lightning: bool = false
## 两次闪电之间的最短随机间隔（秒）
@export_range(1.0, 30.0, 0.5) var lightning_interval_min: float = 6.0
## 两次闪电之间的最长随机间隔（秒）
@export_range(2.0, 40.0, 0.5) var lightning_interval_max: float = 12.5
## 闪电瞬间天光混合的目标冷白色
@export var lightning_sun_color: Color = Color(0.88, 0.94, 1.0, 1.0)
## 闪电瞬间主光额外增加的能量
@export_range(0.0, 5.0, 0.1) var lightning_sun_boost: float = 2.1
## 闪电瞬间补光额外增加的能量
@export_range(0.0, 2.0, 0.05) var lightning_fill_boost: float = 0.95
## 闪电瞬间环境光额外增加的能量
@export_range(0.0, 1.5, 0.05) var lightning_ambient_boost: float = 0.45
## 闪电瞬间后处理曝光额外抬升量
@export_range(0.0, 0.8, 0.02) var lightning_exposure_boost: float = 0.24

@export_group("Particles Ambient")
## 天气粒子受到的环境基础照明色
@export var particle_ambient: Color = Color(0.68, 0.78, 0.64, 1.0)

@export_group("Particles A (Primary: Pollen / Rain)")
## A 组主粒子占总粒子池的比例（如花粉或斜雨丝）
@export_range(0.0, 1.0, 0.02) var particle_a_ratio: float = 0.32
## A 组粒子的世界空间飘落速度（X/Y/Z）
@export var particle_a_vel: Vector3 = Vector3(0.30, -0.14, 0.16)
## A 组粒子水平摇摆（X=摆幅，Y=频率）
@export var particle_a_sway: Vector2 = Vector2(0.65, 0.75)
## A 组粒子随机尺寸范围（X=最小，Y=最大）
@export var particle_a_size: Vector2 = Vector2(0.028, 0.052)
## A 组粒子颜色（Alpha 控制受环境光影响的权重）
@export var particle_a_color: Color = Color(0.96, 0.96, 0.80, 1.0)
## A 组粒子不透明度
@export_range(0.0, 1.0, 0.02) var particle_a_alpha: float = 0.65
## A 组粒子闪烁频率（0 表示不闪烁）
@export_range(0.0, 5.0, 0.1) var particle_a_twinkle: float = 0.0
## A 组粒子按速度方向拉伸的系数（雨丝用 >0，雪/花粉用 0）
@export_range(0.0, 2.0, 0.05) var particle_a_stretch: float = 0.0
## A 组粒子循环生成的高度区间（X=最低 Y，Y=最高 Y）
@export var particle_a_y_range: Vector2 = Vector2(-1.5, 11.0)

@export_group("Particles B (Secondary: Leaves / Mist)")
## B 组次粒子占总粒子池的比例（如飘叶或低空水汽）
@export_range(0.0, 1.0, 0.02) var particle_b_ratio: float = 0.12
## B 组粒子的世界空间飘落速度（X/Y/Z）
@export var particle_b_vel: Vector3 = Vector3(0.24, -0.22, 0.18)
## B 组粒子水平摇摆（X=摆幅，Y=频率）
@export var particle_b_sway: Vector2 = Vector2(0.95, 1.15)
## B 组粒子随机尺寸范围（X=最小，Y=最大）
@export var particle_b_size: Vector2 = Vector2(0.042, 0.072)
## B 组粒子颜色（Alpha 控制受环境光影响的权重）
@export var particle_b_color: Color = Color(0.75, 0.92, 0.48, 0.0)
## B 组粒子不透明度
@export_range(0.0, 1.0, 0.02) var particle_b_alpha: float = 1.0
## B 组粒子闪烁频率（0 表示不闪烁）
@export_range(0.0, 5.0, 0.1) var particle_b_twinkle: float = 2.2
## B 组粒子按速度方向拉伸的系数
@export_range(0.0, 2.0, 0.05) var particle_b_stretch: float = 0.3
## B 组粒子循环生成的高度区间（X=最低 Y，Y=最高 Y）
@export var particle_b_y_range: Vector2 = Vector2(-0.5, 6.5)


func effective_transition_profile() -> WeatherTransitionProfile:
	if transition_profile != null:
		return transition_profile
	return WeatherTransitionProfile.default_profile()


func copy_from(other: WeatherVisualPreset) -> void:
	if other == null:
		return
	transition_seconds = other.transition_seconds
	transition_profile = other.transition_profile
	ambient_sfx = other.ambient_sfx
	sun_color = other.sun_color
	sun_energy = other.sun_energy
	fill_color = other.fill_color
	fill_energy = other.fill_energy
	ambient_color = other.ambient_color
	ambient_energy = other.ambient_energy
	background_color = other.background_color
	mist_color = other.mist_color
	mist_base_y = other.mist_base_y
	mist_scale_h = other.mist_scale_h
	mist_density = other.mist_density
	mist_gain = other.mist_gain
	ground_wetness = other.ground_wetness
	wind_strength = other.wind_strength
	grass_wind_mult = other.grass_wind_mult
	grass_tint = other.grass_tint
	grass_tint_amount = other.grass_tint_amount
	grass_roughness = other.grass_roughness
	exposure = other.exposure
	saturation = other.saturation
	vignette = other.vignette
	shadow_lift = other.shadow_lift
	levels_black = other.levels_black
	levels_white = other.levels_white
	levels_gamma = other.levels_gamma
	allow_lightning = other.allow_lightning
	lightning_interval_min = other.lightning_interval_min
	lightning_interval_max = other.lightning_interval_max
	lightning_sun_color = other.lightning_sun_color
	lightning_sun_boost = other.lightning_sun_boost
	lightning_fill_boost = other.lightning_fill_boost
	lightning_ambient_boost = other.lightning_ambient_boost
	lightning_exposure_boost = other.lightning_exposure_boost
	particle_ambient = other.particle_ambient
	particle_a_ratio = other.particle_a_ratio
	particle_a_vel = other.particle_a_vel
	particle_a_sway = other.particle_a_sway
	particle_a_size = other.particle_a_size
	particle_a_color = other.particle_a_color
	particle_a_alpha = other.particle_a_alpha
	particle_a_twinkle = other.particle_a_twinkle
	particle_a_stretch = other.particle_a_stretch
	particle_a_y_range = other.particle_a_y_range
	particle_b_ratio = other.particle_b_ratio
	particle_b_vel = other.particle_b_vel
	particle_b_sway = other.particle_b_sway
	particle_b_size = other.particle_b_size
	particle_b_color = other.particle_b_color
	particle_b_alpha = other.particle_b_alpha
	particle_b_twinkle = other.particle_b_twinkle
	particle_b_stretch = other.particle_b_stretch
	particle_b_y_range = other.particle_b_y_range


func lerp_from(a: WeatherVisualPreset, b: WeatherVisualPreset, t: float) -> void:
	var w := clampf(t, 0.0, 1.0)
	blend_channels(a, b, w, w, w, w)


func blend_channels(
	a: WeatherVisualPreset,
	b: WeatherVisualPreset,
	lighting_t: float,
	mist_t: float,
	wind_t: float,
	surface_t: float
) -> void:
	if a == null and b == null:
		return
	if a == null:
		copy_from(b)
		return
	if b == null:
		copy_from(a)
		return
	var lw := clampf(lighting_t, 0.0, 1.0)
	var mw := clampf(mist_t, 0.0, 1.0)
	var ww := clampf(wind_t, 0.0, 1.0)
	var sw := clampf(surface_t, 0.0, 1.0)

	transition_seconds = lerpf(a.transition_seconds, b.transition_seconds, lw)
	transition_profile = b.transition_profile if lw >= 0.5 else a.transition_profile
	ambient_sfx = b.ambient_sfx if lw >= 0.5 else a.ambient_sfx

	sun_color = a.sun_color.lerp(b.sun_color, lw)
	sun_energy = lerpf(a.sun_energy, b.sun_energy, lw)
	fill_color = a.fill_color.lerp(b.fill_color, lw)
	fill_energy = lerpf(a.fill_energy, b.fill_energy, lw)
	ambient_color = a.ambient_color.lerp(b.ambient_color, lw)
	ambient_energy = lerpf(a.ambient_energy, b.ambient_energy, lw)
	background_color = a.background_color.lerp(b.background_color, lw)
	exposure = lerpf(a.exposure, b.exposure, lw)
	saturation = lerpf(a.saturation, b.saturation, lw)
	vignette = lerpf(a.vignette, b.vignette, lw)
	shadow_lift = a.shadow_lift.lerp(b.shadow_lift, lw)
	levels_black = lerpf(a.levels_black, b.levels_black, lw)
	levels_white = lerpf(a.levels_white, b.levels_white, lw)
	levels_gamma = lerpf(a.levels_gamma, b.levels_gamma, lw)
	allow_lightning = b.allow_lightning if lw >= 0.5 else a.allow_lightning
	lightning_interval_min = lerpf(a.lightning_interval_min, b.lightning_interval_min, lw)
	lightning_interval_max = lerpf(a.lightning_interval_max, b.lightning_interval_max, lw)
	lightning_sun_color = a.lightning_sun_color.lerp(b.lightning_sun_color, lw)
	lightning_sun_boost = lerpf(a.lightning_sun_boost, b.lightning_sun_boost, lw)
	lightning_fill_boost = lerpf(a.lightning_fill_boost, b.lightning_fill_boost, lw)
	lightning_ambient_boost = lerpf(a.lightning_ambient_boost, b.lightning_ambient_boost, lw)
	lightning_exposure_boost = lerpf(a.lightning_exposure_boost, b.lightning_exposure_boost, lw)
	particle_ambient = a.particle_ambient.lerp(b.particle_ambient, lw)

	mist_color = a.mist_color.lerp(b.mist_color, mw)
	mist_base_y = lerpf(a.mist_base_y, b.mist_base_y, mw)
	mist_scale_h = lerpf(a.mist_scale_h, b.mist_scale_h, mw)
	mist_density = lerpf(a.mist_density, b.mist_density, mw)
	mist_gain = lerpf(a.mist_gain, b.mist_gain, mw)

	wind_strength = lerpf(a.wind_strength, b.wind_strength, ww)
	grass_wind_mult = lerpf(a.grass_wind_mult, b.grass_wind_mult, ww)

	ground_wetness = lerpf(a.ground_wetness, b.ground_wetness, sw)
	grass_tint = a.grass_tint.lerp(b.grass_tint, sw)
	grass_tint_amount = lerpf(a.grass_tint_amount, b.grass_tint_amount, sw)
	grass_roughness = lerpf(a.grass_roughness, b.grass_roughness, sw)
