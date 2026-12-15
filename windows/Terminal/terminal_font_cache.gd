class_name TerminalFontCache
extends RefCounted

const FALLBACK_FONTS: Array[String] = [
	"OpenMono Nerd", "OpenMono Nerd Font Mono", "JetBrainsMono Nerd Font Mono",
	"CaskaydiaMono Nerd Font Mono", "Maple Mono NF", "MesloLGS NF",
	"Cascadia Mono", "Consolas", "JetBrains Mono", "DejaVu Sans Mono",
	"Liberation Mono", "Courier New", "monospace",
]
const CJK_FALLBACK_FONTS: Array[String] = [
	"Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC",
	"Source Han Sans SC", "Sarasa Mono SC", "PingFang SC", "SimHei",
]
const BUNDLED_NERD_FONTS: Array[String] = [
	"res://assets/fonts/OpenMonoNerd-Regular.ttf",
	"res://assets/fonts/JetBrainsMonoNerdFontMono-Regular.ttf",
	"res://assets/fonts/MapleMono-NF-Regular.ttf",
]
const BUNDLED_OPENMONO_REGULAR: String = "res://assets/fonts/OpenMonoNerd-Regular.ttf"
const BUNDLED_OPENMONO_BOLD: String = "res://assets/fonts/OpenMonoNerd-Bold.ttf"
const BUNDLED_OPENMONO_ITALIC: String = "res://assets/fonts/OpenMonoNerd-Italic.ttf"
const BUNDLED_OPENMONO_BOLD_ITALIC: String = "res://assets/fonts/OpenMonoNerd-BoldItalic.ttf"
const BOLD_EMBOLDEN: float = 0.6
const ITALIC_SKEW: float = -0.22
const GLYPH_CACHE_LIMIT: int = 2048

static var _shared_font: Font
static var _shared_cjk_font: Font
static var _shared_variations: Dictionary = {}
static var _active_instances: int = 0

var font: Font
var cjk_font: Font
var font_size: int = 16
var cell_size: Vector2 = Vector2(8.0, 16.0)
var ascent: float = 0.0

var _metrics_font: Font
var _metrics_cjk_font: Font
var _metrics_font_size: int = -1
var _has_nerd_font_cached: int = -1
var _cjk_hit_cache: Dictionary = {}
var _wide_offset_cache: Dictionary = {}
var _bold_font: Font
var _italic_font: Font
var _bold_italic_font: Font
var _ui_font: FontVariation
var _bold_cjk_font: FontVariation
var _italic_cjk_font: FontVariation
var _bold_italic_cjk_font: FontVariation


static func register_instance() -> void:
	_active_instances += 1


static func unregister_instance() -> void:
	_active_instances = maxi(_active_instances - 1, 0)
	if _active_instances == 0:
		_shared_font = null
		_shared_cjk_font = null
		_shared_variations.clear()


static func _get_shared_style_fonts(base: Font) -> Array[Font]:
	var key := base.get_instance_id()
	var existing: Variant = _shared_variations.get(key)
	if existing != null:
		return existing
	if base.resource_path == BUNDLED_OPENMONO_REGULAR:
		var b_font := _try_load_font(BUNDLED_OPENMONO_BOLD)
		var i_font := _try_load_font(BUNDLED_OPENMONO_ITALIC)
		var bi_font := _try_load_font(BUNDLED_OPENMONO_BOLD_ITALIC)
		if b_font != null and i_font != null and bi_font != null:
			var native_tuple: Array[Font] = [b_font, i_font, bi_font]
			_shared_variations[key] = native_tuple
			return native_tuple
	var synth := _get_shared_variations(base)
	var synth_tuple: Array[Font] = [synth[0], synth[1], synth[2]]
	_shared_variations[key] = synth_tuple
	return synth_tuple


static func _try_load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Font
	return null


static func _get_shared_variations(base: Font) -> Array[FontVariation]:
	var key := base.get_instance_id() + 1
	var existing: Variant = _shared_variations.get(key)
	if existing != null:
		return existing
	var bold_v := FontVariation.new()
	bold_v.base_font = base
	bold_v.variation_embolden = BOLD_EMBOLDEN
	var italic_v := FontVariation.new()
	italic_v.base_font = base
	italic_v.variation_transform = Transform2D(
			Vector2(1.0, 0.0),
			Vector2(ITALIC_SKEW, 1.0),
			Vector2.ZERO
	)
	var bold_italic_v := FontVariation.new()
	bold_italic_v.base_font = base
	bold_italic_v.variation_embolden = BOLD_EMBOLDEN
	bold_italic_v.variation_transform = Transform2D(
			Vector2(1.0, 0.0),
			Vector2(ITALIC_SKEW, 1.0),
			Vector2.ZERO
	)
	var tuple: Array[FontVariation] = [bold_v, italic_v, bold_italic_v]
	_shared_variations[key] = tuple
	return tuple


static func _load_bundled_nerd_font() -> Font:
	for font_path in BUNDLED_NERD_FONTS:
		if ResourceLoader.exists(font_path):
			var loaded := ResourceLoader.load(font_path) as Font
			if loaded != null:
				return loaded
	return null


func ensure_fonts(override_font: Font, override_cjk: Font) -> void:
	if override_font != null:
		font = override_font
	else:
		if _shared_font == null:
			_shared_font = _load_bundled_nerd_font()
			if _shared_font == null:
				var system_font := SystemFont.new()
				system_font.font_names = PackedStringArray(FALLBACK_FONTS)
				_shared_font = system_font
		font = _shared_font
	if override_cjk != null:
		cjk_font = override_cjk
	else:
		if _shared_cjk_font == null:
			var cjk_system_font := SystemFont.new()
			cjk_system_font.font_names = PackedStringArray(CJK_FALLBACK_FONTS)
			_shared_cjk_font = cjk_system_font
		cjk_font = _shared_cjk_font


func refresh_metrics(target_font: Font, target_cjk: Font, target_size: int) -> bool:
	if target_font == null:
		return false
	font = target_font
	cjk_font = target_cjk
	font_size = target_size
	if (
			font == _metrics_font
			and cjk_font == _metrics_cjk_font
			and font_size == _metrics_font_size
	):
		return false
	_metrics_font = font
	_metrics_cjk_font = cjk_font
	_metrics_font_size = font_size
	_has_nerd_font_cached = -1
	_cjk_hit_cache.clear()
	_wide_offset_cache.clear()
	var char_width := font.get_char_size("M".unicode_at(0), font_size).x
	cell_size.x = maxf(ceilf(char_width), 1.0)
	cell_size.y = maxf(ceilf(font.get_height(font_size)), 1.0)
	ascent = font.get_ascent(font_size)
	var base_vars := _get_shared_style_fonts(font)
	_bold_font = base_vars[0]
	_italic_font = base_vars[1]
	_bold_italic_font = base_vars[2]
	_ui_font = null
	if cjk_font != null:
		var cjk_vars := _get_shared_variations(cjk_font)
		_bold_cjk_font = cjk_vars[0]
		_italic_cjk_font = cjk_vars[1]
		_bold_italic_cjk_font = cjk_vars[2]
	else:
		_bold_cjk_font = null
		_italic_cjk_font = null
		_bold_italic_cjk_font = null
	return true


func has_nerd_font() -> bool:
	if _has_nerd_font_cached < 0:
		_has_nerd_font_cached = 1 if (font != null and font.has_char(0xE0B0)) else 0
	return _has_nerd_font_cached == 1


func get_ui_font() -> Font:
	if _ui_font == null and font != null:
		_ui_font = FontVariation.new()
		_ui_font.base_font = font
		if cjk_font != null:
			_ui_font.fallbacks = [cjk_font]
	return _ui_font if _ui_font != null else font


func pick_font(code: int, wide: bool, bold: bool, italic: bool = false) -> Font:
	if wide and cjk_font != null and _cjk_has_char(code):
		return _pick_cjk_font(bold, italic)
	return _pick_latin_font(bold, italic)


func wide_center_offset(code: int, draw_font: Font) -> float:
	var key := (draw_font.get_instance_id() << 21) | (code & 0x1FFFFF)
	var cached: Variant = _wide_offset_cache.get(key)
	if cached != null:
		return float(cached)
	var glyph_width := draw_font.get_char_size(code, font_size).x
	var offset: float = 0.0
	var double_w := cell_size.x * 2.0
	if glyph_width > 0.0 and glyph_width < double_w:
		offset = (double_w - glyph_width) * 0.5
	if _wide_offset_cache.size() >= GLYPH_CACHE_LIMIT:
		_wide_offset_cache.clear()
	_wide_offset_cache[key] = offset
	return offset


func _pick_cjk_font(bold: bool, italic: bool) -> Font:
	if bold and italic and _bold_italic_cjk_font != null:
		return _bold_italic_cjk_font
	if bold and _bold_cjk_font != null:
		return _bold_cjk_font
	if italic and _italic_cjk_font != null:
		return _italic_cjk_font
	return cjk_font


func _pick_latin_font(bold: bool, italic: bool) -> Font:
	if bold and italic and _bold_italic_font != null:
		return _bold_italic_font
	if bold and _bold_font != null:
		return _bold_font
	if italic and _italic_font != null:
		return _italic_font
	return font


func _cjk_has_char(code: int) -> bool:
	var cached: Variant = _cjk_hit_cache.get(code)
	if cached != null:
		return bool(cached)
	var hit := cjk_font.has_char(code)
	if _cjk_hit_cache.size() >= GLYPH_CACHE_LIMIT:
		_cjk_hit_cache.clear()
	_cjk_hit_cache[code] = hit
	return hit
