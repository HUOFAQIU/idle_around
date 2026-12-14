class_name TerminalWidth
extends RefCounted

const ZERO_WIDTH_RANGES: Array[Vector2i] = [
	Vector2i(0x0300, 0x036F),
	Vector2i(0x0483, 0x0489),
	Vector2i(0x0591, 0x05BD),
	Vector2i(0x0610, 0x061A),
	Vector2i(0x064B, 0x065F),
	Vector2i(0x0670, 0x0670),
	Vector2i(0x06D6, 0x06DC),
	Vector2i(0x06DF, 0x06E4),
	Vector2i(0x06E7, 0x06E8),
	Vector2i(0x06EA, 0x06ED),
	Vector2i(0x0900, 0x0903),
	Vector2i(0x093A, 0x094F),
	Vector2i(0x0E31, 0x0E31),
	Vector2i(0x0E34, 0x0E3A),
	Vector2i(0x0E47, 0x0E4E),
	Vector2i(0x1160, 0x11FF),
	Vector2i(0x1AB0, 0x1AFF),
	Vector2i(0x1DC0, 0x1DFF),
	Vector2i(0x200B, 0x200F),
	Vector2i(0x202A, 0x202E),
	Vector2i(0x2060, 0x206F),
	Vector2i(0x20D0, 0x20FF),
	Vector2i(0xFE00, 0xFE0F),
	Vector2i(0xFE20, 0xFE2F),
	Vector2i(0xFEFF, 0xFEFF),
	Vector2i(0x1F3FB, 0x1F3FF),
	Vector2i(0xE0100, 0xE01EF),
]

const WIDE_RANGES: Array[Vector2i] = [
	Vector2i(0x1100, 0x115F),
	Vector2i(0x2E80, 0x303E),
	Vector2i(0x3041, 0x33FF),
	Vector2i(0x3400, 0x4DBF),
	Vector2i(0x4E00, 0x9FFF),
	Vector2i(0xA000, 0xA4CF),
	Vector2i(0xA960, 0xA97F),
	Vector2i(0xAC00, 0xD7A3),
	Vector2i(0xF900, 0xFAFF),
	Vector2i(0xFE10, 0xFE19),
	Vector2i(0xFE30, 0xFE6F),
	Vector2i(0xFF00, 0xFF60),
	Vector2i(0xFFE0, 0xFFE6),
	Vector2i(0x1F000, 0x1FAFF),
	Vector2i(0x20000, 0x2FFFD),
	Vector2i(0x30000, 0x3FFFD),
]


static func columns(code: int) -> int:
	if code < 0x0300:
		return 1
	if code >= 0x4E00 and code <= 0x9FFF:
		return 2
	if _in_ranges(code, ZERO_WIDTH_RANGES):
		return 0
	if code < 0x1100:
		return 1
	if _in_ranges(code, WIDE_RANGES):
		return 2
	return 1


static func text_columns(text: String) -> int:
	var total: int = 0
	for i in text.length():
		total += columns(text.unicode_at(i))
	return total


static func _in_ranges(code: int, ranges: Array[Vector2i]) -> bool:
	var low: int = 0
	var high := ranges.size() - 1
	while low <= high:
		var mid := (low + high) >> 1
		var r := ranges[mid]
		if code < r.x:
			high = mid - 1
		elif code > r.y:
			low = mid + 1
		else:
			return true
	return false
