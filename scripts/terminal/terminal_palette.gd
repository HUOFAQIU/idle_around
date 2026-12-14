class_name TerminalPalette
extends RefCounted

const DEFAULT_FG_COLOR := Color("#e6edf3")
const DEFAULT_BG_COLOR := Color("#0d0f14")

const COLORS: Array[Color] = [
	DEFAULT_BG_COLOR, Color("#f38ba8"), Color("#74d69c"), Color("#f2cd87"),
	Color("#7aa2f7"), Color("#c6a0f6"), Color("#7dcfff"), Color("#d8dee9"),
	Color("#5c6773"), Color("#ffa4be"), Color("#94e8b5"), Color("#fae0a2"),
	Color("#9ab8ff"), Color("#d8b9ff"), Color("#9ce0ff"), Color("#f8fafc"),
]

static var _palette_256: PackedColorArray = PackedColorArray()


static func color(index: int) -> Color:
	return COLORS[clampi(index, 0, COLORS.size() - 1)]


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


static func _init_palette_256() -> void:
	_palette_256.resize(256)
	for i in 16:
		_palette_256[i] = COLORS[i]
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
