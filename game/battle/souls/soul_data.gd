class_name SoulData
extends ItemData

enum Size {
	SMALL,
	MEDIUM,
	LARGE,
}

const SIZE_TAGS: Array[StringName] = [
	&"Soul.tags.Small",
	&"Soul.tags.Medium",
	&"Soul.tags.Large",
]

const SIZE_TO_TAG := {
	Size.SMALL: &"Soul.tags.Small",
	Size.MEDIUM: &"Soul.tags.Medium",
	Size.LARGE: &"Soul.tags.Large",
}

const SIZE_TO_GRID := {
	&"Soul.tags.Small": Vector2i(1, 2),
	&"Soul.tags.Medium": Vector2i(2, 2),
	&"Soul.tags.Large": Vector2i(3, 2),
}

const SIZE_TO_ICON := {
	&"Soul.tags.Small": "res://assets/textures/soul_small.png",
	&"Soul.tags.Medium": "res://assets/textures/soul_medium.png",
	&"Soul.tags.Large": "res://assets/textures/soul_large.png",
}

const SCANLINE_SHADER_PATH: String = "res://assets/shaders/soul_scanline.gdshader"
const DEFAULT_LINE_COLOR := Color(0.54902, 0.85098, 1.0, 1.0)
const DEFAULT_FREEZE_COLOR := Color(0.58, 0.86, 1.0, 1.0)
const DEFAULT_BAND_WIDTH: float = 0.16
const DEFAULT_INTENSITY: float = 1.0

const PLACEHOLDER_ALIASES: Array[String] = [
	"cooldown",
	"cast_times",
	"use_range",
]

## 统一属性表模板基础值（键见 SoulAttrKeys，例：cooldown_max / damage / multicast）
@export var base_attributes: Dictionary = {}

## tooltip 正文段落；格式化器用分隔线连接，{属性键}/{cooldown}/{cast_times}/{use_range} 与自定义变量会自动替换。
@export var tooltip_blocks: Array[String] = []

## 魂灵类型：语义分类（例：Soul.types.Wolf），显示名见 SoulText
@export var types: Array[StringName] = []

## 魂灵标签：见闻窗口筛选用（例：Soul.tags.Small、Soul.tags.Burn）
@export var tags: Array[StringName] = []

## 情绪参数范围：情绪 ID → Vector2(最低端值, 最高端值)；占比 0 取左端，100 取右端。
@export var emotion_ranges: Dictionary = {}

## 实例情绪构成：情绪 ID → 整数百分比，合计 100；模板为空，由掉落时 roll 写入。
@export var emotions: Dictionary = {}

@export_group("使用范围")
## 九环使用范围位掩码（0 = 无限；勾选近一~远三任意组合）
@export_flags("近一", "近二", "近三", "中一", "中二", "中三", "远一", "远二", "远三") var use_rings: int = 0


static func collect_effect_problems(
		problems: Array[String],
		effect: CombatEffectDef,
		owner_id: StringName,
		checked_effects: Dictionary
) -> void:
	if effect == null:
		return
	var effect_id := effect.get_instance_id()
	if checked_effects.has(effect_id):
		return
	checked_effects[effect_id] = true
	_check_effect_tags(problems, effect, owner_id)
	_check_effect_amounts(problems, effect, owner_id)


static func _check_effect_tags(
		problems: Array[String],
		effect: CombatEffectDef,
		owner_id: StringName
) -> void:
	for tag in effect.granted_tags:
		_check_tag(problems, tag, "", "效果 %s 的 granted_tags" % owner_id)
	for tag in effect.application_cue_tags:
		_check_tag(problems, tag, "Cue.", "效果 %s 的 application_cue_tags" % owner_id)
	for tag in effect.persistent_cue_tags:
		_check_tag(problems, tag, "Cue.", "效果 %s 的 persistent_cue_tags" % owner_id)
	for tag in effect.periodic_cue_tags:
		_check_tag(problems, tag, "Cue.", "效果 %s 的 periodic_cue_tags" % owner_id)
	for tag in effect.removal_cue_tags:
		_check_tag(problems, tag, "Cue.", "效果 %s 的 removal_cue_tags" % owner_id)


static func _check_effect_amounts(
		problems: Array[String],
		effect: CombatEffectDef,
		owner_id: StringName
) -> void:
	if effect.kind == CombatEffectDef.Kind.APPLY_STATUS:
		if not StatusText.NAMES.has(effect.attribute_name):
			problems.append("效果 %s 的 attribute_name 不合法：%s（应为 burn / poison / regen）" % [owner_id, effect.attribute_name])
		if effect.base_amount < 0.0:
			problems.append("效果 %s 的 base_amount 不能为负：%s" % [owner_id, effect.base_amount])
	elif effect.kind == CombatEffectDef.Kind.DEAL_DAMAGE or effect.kind == CombatEffectDef.Kind.HEAL:
		if effect.base_amount < 0.0:
			problems.append("效果 %s 的 base_amount 不能为负：%s" % [owner_id, effect.base_amount])
		if (
				effect.kind == CombatEffectDef.Kind.HEAL
				and (effect.cleanse_ratio < 0.0 or effect.cleanse_ratio > 1.0)
		):
			problems.append("效果 %s 的 cleanse_ratio 必须在 0～1：%s" % [owner_id, effect.cleanse_ratio])


static func _check_tag(
		problems: Array[String],
		tag: StringName,
		required_prefix: String,
		context: String
) -> void:
	if tag.is_empty():
		return
	var text := String(tag)
	if not _is_valid_tag(text):
		problems.append("%s 不是合法 GAS 标签：%s" % [context, text])
		return
	if not required_prefix.is_empty() and not text.begins_with(required_prefix):
		problems.append("%s 应以 %s 开头：%s" % [context, required_prefix, text])


static func _is_prefixed_tag(value: StringName, prefix: String) -> bool:
	var text := String(value)
	return text.begins_with(prefix) and _is_valid_tag(text.trim_prefix(prefix))


static func _is_valid_tag(text: String) -> bool:
	if text.is_empty():
		return false
	for seg in text.split("."):
		if seg.is_empty():
			return false
		var first := seg.unicode_at(0)
		var is_upper := first >= 65 and first <= 90
		var is_lower := first >= 97 and first <= 122
		if not is_upper and not is_lower:
			return false
	return true


static func _build_default_scanline_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	if ResourceLoader.exists(SCANLINE_SHADER_PATH):
		mat.shader = ResourceLoader.load(SCANLINE_SHADER_PATH) as Shader
	mat.set_shader_parameter("line_color", DEFAULT_LINE_COLOR)
	mat.set_shader_parameter("band_width", DEFAULT_BAND_WIDTH)
	mat.set_shader_parameter("intensity", DEFAULT_INTENSITY)
	mat.set_shader_parameter("enable", 0.0)
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("freeze", 0.0)
	mat.set_shader_parameter("freeze_color", DEFAULT_FREEZE_COLOR)
	return mat


func _init() -> void:
	category = "SOUL"
	_configure()
	_apply_defaults()


func _configure() -> void:
	pass


func _apply_defaults() -> void:
	var st := size_tag()
	if st != &"" and SIZE_TO_GRID.has(st):
		var grid: Vector2i = SIZE_TO_GRID[st]
		columns = grid.x
		rows = grid.y
	if icon == null:
		var icon_path := String(SIZE_TO_ICON.get(st, SIZE_TO_ICON[&"Soul.tags.Small"]))
		if ResourceLoader.exists(icon_path):
			icon = ResourceLoader.load(icon_path) as Texture2D
	if material == null:
		material = _build_default_scanline_material()


func set_size(size: Size) -> void:
	var st: StringName = SIZE_TO_TAG.get(size, &"Soul.tags.Small")
	var next: Array[StringName] = [st]
	for tag in tags:
		if not SIZE_TAGS.has(tag) and not next.has(tag):
			next.append(tag)
	tags = next
	var grid: Vector2i = SIZE_TO_GRID[st]
	columns = grid.x
	rows = grid.y


func set_types(list: Array) -> void:
	var next: Array[StringName] = []
	for raw in list:
		var text := String(raw)
		if text.is_empty():
			continue
		var normalized := StringName(text if text.begins_with("Soul.types.") else ("Soul.types." + text))
		if not next.has(normalized):
			next.append(normalized)
	types = next


func set_tags(list: Array) -> void:
	var next: Array[StringName] = []
	var cur_size := size_tag()
	if cur_size != &"":
		next.append(cur_size)
	for raw in list:
		var text := String(raw)
		if text.is_empty():
			continue
		var normalized := StringName(text if text.begins_with("Soul.tags.") else ("Soul.tags." + text))
		if not next.has(normalized):
			next.append(normalized)
	tags = next
	var st := size_tag()
	if st != &"" and SIZE_TO_GRID.has(st):
		var grid: Vector2i = SIZE_TO_GRID[st]
		columns = grid.x
		rows = grid.y


func set_tooltip(text: String) -> void:
	var next: Array[String] = []
	var trimmed := text.strip_edges()
	if not trimmed.is_empty():
		for part in trimmed.split("\n---\n"):
			var block := part.strip_edges()
			if not block.is_empty():
				next.append(block)
	tooltip_blocks = next


func is_active_soul() -> bool:
	return (
			float(base_attributes.get(SoulAttrKeys.COOLDOWN_MAX, 0.0)) > 0.0
			or emotion_ranges.has(SoulEmotion.COOLDOWN)
	)


func on_use(_ctx: SoulCombatCtx) -> void:
	pass


func event_hooks() -> Array[Dictionary]:
	return []


func compute_auras(_ctx: SoulAuraCtx) -> void:
	pass


func compute_derived(_ctx: SoulAuraCtx) -> void:
	pass


func tooltip_vars(_preview: Variant) -> Dictionary:
	return {}


func stepped_emotions() -> Array[StringName]:
	return []


func passive_effects() -> Array[CombatEffectDef]:
	return []


func declared_cues() -> Array[StringName]:
	return []


func make_instance() -> ItemData:
	var instance := super.make_instance() as SoulData
	instance.emotions = emotions.duplicate()
	instance.base_attributes = base_attributes.duplicate()
	instance.emotion_ranges = emotion_ranges.duplicate()
	instance.types = types.duplicate()
	instance.tags = tags.duplicate()
	instance.tooltip_blocks = tooltip_blocks.duplicate()
	if material != null:
		instance.material = material.duplicate() as ShaderMaterial
	return instance


func use_ring_mask() -> int:
	return use_rings & NineRings.ALL_RINGS_MASK


func use_ring_label() -> String:
	return NineRings.format_mask(use_ring_mask())


func size_tag() -> StringName:
	for tag in SIZE_TAGS:
		if tags.has(tag):
			return tag
	return &""


func collect_problems() -> Array[String]:
	var problems: Array[String] = []
	_check_type_tags(problems)
	_check_size_tags(problems)
	_check_soul_fields(problems)
	for cue in declared_cues():
		_check_tag(problems, cue, "Cue.", "魂灵 %s 的 declared_cues" % content_id)
	_collect_hook_problems(problems)
	var checked_effects: Dictionary = {}
	for effect in passive_effects():
		if effect != null:
			collect_effect_problems(problems, effect, content_id, checked_effects)
	_collect_placeholder_problems(problems)
	return problems


func _check_type_tags(problems: Array[String]) -> void:
	for type in types:
		if not _is_prefixed_tag(type, "Soul.types."):
			problems.append("魂灵 %s 的类型应为 Soul.types.<PascalName>：%s" % [content_id, type])


func _check_size_tags(problems: Array[String]) -> void:
	var size_count: int = 0
	for tag in tags:
		if not _is_prefixed_tag(tag, "Soul.tags."):
			problems.append("魂灵 %s 的标签应为 Soul.tags.<PascalName>：%s" % [content_id, tag])
		if SIZE_TAGS.has(tag):
			size_count += 1
	if size_count != 1:
		problems.append("魂灵 %s 必须且只能带一个尺寸标签（Small/Medium/Large）：实际 %d 个" % [content_id, size_count])
	else:
		var st := size_tag()
		var expected_cols := 1 if st == &"Soul.tags.Small" else (2 if st == &"Soul.tags.Medium" else 3)
		if columns != expected_cols or rows != 2:
			problems.append("魂灵 %s 的占格 %dx%d 与尺寸标签 %s 不匹配（应为 %dx2）" % [content_id, columns, rows, st, expected_cols])


func _check_soul_fields(problems: Array[String]) -> void:
	for raw_emo in emotion_ranges:
		var emo_id := StringName(String(raw_emo))
		if not SoulEmotion.is_valid(emo_id):
			problems.append("魂灵 %s 的 emotion_ranges 包含未知情绪键：%s" % [content_id, emo_id])
	for block in tooltip_blocks:
		if block.contains("[color") or block.contains("[/color]") or block.contains("\u001b"):
			problems.append("魂灵 %s 的 tooltip_blocks 应为纯文本+占位符，禁止写死 BBCode/ANSI" % content_id)
	for raw_key in base_attributes:
		var attr_key := StringName(String(raw_key))
		if not SoulAttrKeys.is_known(attr_key):
			problems.append("魂灵 %s 的 base_attributes 包含未知属性键：%s" % [content_id, attr_key])


func _collect_hook_problems(problems: Array[String]) -> void:
	var hooks := event_hooks()
	for index in hooks.size():
		var hook: Variant = hooks[index]
		var hook_no := index + 1
		if not (hook is Dictionary):
			problems.append("魂灵 %s 的第 %d 条事件钩子不是 Dictionary" % [content_id, hook_no])
			continue
		var dict := hook as Dictionary
		var events_raw: Variant = dict.get("events", [])
		if not (events_raw is Array) or (events_raw as Array).is_empty():
			problems.append("魂灵 %s 的第 %d 条事件钩子缺少 events" % [content_id, hook_no])
		else:
			for ev in events_raw as Array:
				_check_tag(problems, StringName(String(ev)), "Event.", "魂灵 %s 的 event_hooks" % content_id)
		var handler: Variant = dict.get("handler", Callable())
		if not (handler is Callable) or not (handler as Callable).is_valid():
			problems.append("魂灵 %s 的第 %d 条事件钩子缺少有效 handler" % [content_id, hook_no])


func _collect_placeholder_problems(problems: Array[String]) -> void:
	if tooltip_blocks.is_empty():
		return
	var known := _known_placeholders()
	var rx := RegEx.new()
	rx.compile("\\{([a-zA-Z0-9_]+)\\}")
	for block in tooltip_blocks:
		for m in rx.search_all(block):
			var token := m.get_string(1)
			if not known.has(token):
				problems.append("魂灵 %s 的 tooltip 占位符未定义：{%s}" % [content_id, token])


func _known_placeholders() -> Dictionary:
	var known: Dictionary = {}
	for k in SoulAttrKeys.ALL_KEYS:
		known[String(k)] = true
	for alias in PLACEHOLDER_ALIASES:
		known[alias] = true
	for raw_k in tooltip_vars(null):
		known[String(raw_k)] = true
	var dummy := DummyPreviewEntry.new()
	dummy.soul = self
	dummy.slot = SoulSlot.new()
	dummy.slot.soul = self
	dummy.attributes = SoulAttributes.new()
	dummy.attributes.seed_from_soul(self, base_attributes)
	var ctx := SoulAuraCtx.new(dummy, [dummy], false)
	compute_auras(ctx)
	compute_derived(ctx)
	for raw_k in dummy.tooltip_vars:
		known[String(raw_k)] = true
	return known


class DummyPreviewEntry:
	extends RefCounted

	var soul: SoulData
	var slot: SoulSlot
	var attributes: SoulAttributes
	var tooltip_vars: Dictionary = {}
