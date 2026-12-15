class_name WeatherDef
extends Resource

const ContentNamingScript: GDScript = preload("res://scripts/content/content_naming.gd")

@export_group("Identity")
## 运行期稳定天气 ID（如 clear_weather / rain_weather）
@export var content_id: StringName = &""
## 天气显示名（战报与 Tooltip 使用）
@export var display_name: String = ""
## 战斗 HUD 按钮简称（受 pixel9.fnt 字库限制，须使用 ASCII 字符）
@export var short_label: String = "CLEAR"
## 天气图标
@export var icon: Texture2D
## 天气规则说明文本
@export_multiline var description: String = ""
## 天气分类标签（须以 Weather. 开头，如 Weather.Rain / Weather.Wet）
@export var tags: Array[StringName] = []

@export_group("Rules")
## 天气阶级（高阶级不可被低阶级覆盖，默认 0 为常规天气）
@export_range(0, 10, 1) var tier: int = 0
## 周期效果跳动间隔（秒，0 表示无周期效果）
@export_range(0.0, 60.0, 0.1) var tick_interval: float = 0.0

@export_group("Visual")
## 对应的 3D 表现预设（纯视觉与环境音效）
@export var visual_preset: WeatherVisualPreset


func _init() -> void:
	_configure()


func _configure() -> void:
	pass


func has_tag(tag: StringName) -> bool:
	if tag == &"":
		return false
	var text := String(tag)
	var normalized := tag if text.begins_with("Weather.") else StringName("Weather." + text)
	return tags.has(normalized)


func on_enter(_ctx: Variant) -> void:
	pass


func on_exit(_ctx: Variant) -> void:
	pass


func on_unit_added(_ctx: Variant, _unit: Variant) -> void:
	pass


func on_tick(_ctx: Variant) -> void:
	pass


func apply_aura(_ctx: Variant) -> void:
	pass


func modify_effect_magnitude(
		_spec: Variant,
		_target: Variant,
		_source: Variant,
		_effect_kind: int,
		amount: float
) -> float:
	return amount


func modify_combat_deltas(
		_spec: Variant,
		_target: Variant,
		_source: Variant,
		_deltas: Dictionary
) -> void:
	pass


func collect_problems() -> Array[String]:
	var problems: Array[String] = []
	if display_name.strip_edges().is_empty():
		problems.append("天气 %s 缺少 display_name" % content_id)
	_check_short_label(problems)
	if tier < 0:
		problems.append("天气 %s 的 tier 不能为负：%d" % [content_id, tier])
	if tick_interval < 0.0:
		problems.append("天气 %s 的 tick_interval 不能为负：%s" % [content_id, tick_interval])
	for tag in tags:
		var text := String(tag)
		if not text.begins_with("Weather.") or not ContentNamingScript.is_valid_tag(text):
			problems.append("天气 %s 的标签须为 Weather.<PascalName> 且符合 GAS 标签规范：%s" % [content_id, text])
	return problems


func _check_short_label(problems: Array[String]) -> void:
	var label := short_label.strip_edges()
	if label.is_empty():
		problems.append("天气 %s 缺少 short_label" % content_id)
	else:
		for i in label.length():
			var code := label.unicode_at(i)
			if code < 32 or code > 126:
				problems.append("天气 %s 的 short_label 必须为 ASCII（pixel9 字库限制）：%s" % [content_id, short_label])
				break
