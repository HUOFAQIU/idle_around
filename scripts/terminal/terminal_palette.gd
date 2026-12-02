class_name TerminalPalette
extends RefCounted

const DEFAULT_FG: String = "#e6edf3"
const DEFAULT_BG: String = "#0d0f14"

const DEFAULT_FG_COLOR: Color = Color(230.0 / 255.0, 237.0 / 255.0, 243.0 / 255.0, 1.0)
const DEFAULT_BG_COLOR: Color = Color(13.0 / 255.0, 15.0 / 255.0, 20.0 / 255.0, 1.0)

const COLORS: Array[String] = [
	"#0d0f14", "#f38ba8", "#74d69c", "#f2cd87",
	"#7aa2f7", "#c6a0f6", "#7dcfff", "#d8dee9",
	"#5c6773", "#ffa4be", "#94e8b5", "#fae0a2",
	"#9ab8ff", "#d8b9ff", "#9ce0ff", "#f8fafc",
]

static var _palette_16: PackedColorArray = PackedColorArray()
static var _palette_256: PackedColorArray = PackedColorArray()


static func color(index: int) -> Color:
	if _palette_16.is_empty():
		_init_palette_16()
	return _palette_16[clampi(index, 0, _palette_16.size() - 1)]


static func color_256(index: int) -> Color:
	if index < 0:
		return color(0)
	if index < 16:
		return color(index)
	if index >= 256:
		return color(7)
	if _palette_256.is_empty():
		_init_palette_256()
	return _palette_256[index]


static func default_fg() -> Color:
	return DEFAULT_FG_COLOR


static func default_bg() -> Color:
	return DEFAULT_BG_COLOR


static func _init_palette_16() -> void:
	_palette_16.resize(COLORS.size())
	for i in COLORS.size():
		_palette_16[i] = Color.html(COLORS[i])


static func _init_palette_256() -> void:
	if _palette_16.is_empty():
		_init_palette_16()
	_palette_256.resize(256)
	for i in 16:
		_palette_256[i] = _palette_16[i]
	for i in range(16, 232):
		var value := i - 16
		var red := floori(value / 36.0)
		var green := floori((value % 36) / 6.0)
		var blue := value % 6
		_palette_256[i] = Color8(_cube_level(red), _cube_level(green), _cube_level(blue))
	for i in range(232, 256):
		var level := 8 + (i - 232) * 10
		_palette_256[i] = Color8(level, level, level)


static func _cube_level(value: int) -> int:
	return 0 if value == 0 else 55 + value * 40
