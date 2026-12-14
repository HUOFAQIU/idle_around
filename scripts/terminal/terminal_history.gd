class_name TerminalHistory
extends RefCounted

const SPACE: int = 32
const WIDE_CONTINUATION: int = -1

var cols: int = 0
var capacity: int = 0
var count: int = 0
var pushed: int = 0

var _start: int = 0
var _rows_chars: Array[PackedInt32Array] = []
var _rows_fg: Array[PackedColorArray] = []
var _rows_bg: Array[PackedColorArray] = []
var _rows_attrs: Array[PackedByteArray] = []


func _init(initial_cols: int = 80, line_capacity: int = 1000) -> void:
	cols = maxi(initial_cols, 1)
	capacity = maxi(line_capacity, 0)


func push_row(
		chars: PackedInt32Array,
		fg_colors: PackedColorArray,
		bg_colors: PackedColorArray,
		attrs: PackedByteArray,
		source_base: int
) -> void:
	if capacity <= 0:
		return
	var row_end := source_base + cols
	var row_chars := chars.slice(source_base, row_end)
	var row_fg := fg_colors.slice(source_base, row_end)
	var row_bg := bg_colors.slice(source_base, row_end)
	var row_attrs := attrs.slice(source_base, row_end)
	if count < capacity:
		if _rows_chars.size() < capacity:
			_rows_chars.append(row_chars)
			_rows_fg.append(row_fg)
			_rows_bg.append(row_bg)
			_rows_attrs.append(row_attrs)
		else:
			_rows_chars[count] = row_chars
			_rows_fg[count] = row_fg
			_rows_bg[count] = row_bg
			_rows_attrs[count] = row_attrs
		count += 1
	else:
		_rows_chars[_start] = row_chars
		_rows_fg[_start] = row_fg
		_rows_bg[_start] = row_bg
		_rows_attrs[_start] = row_attrs
		_start = (_start + 1) % capacity
	pushed += 1


func resize_cols(new_cols: int) -> void:
	cols = maxi(new_cols, 1)


func clear() -> void:
	count = 0
	_start = 0
	pushed = 0
	_rows_chars.clear()
	_rows_fg.clear()
	_rows_bg.clear()
	_rows_attrs.clear()


func get_row_chars(logical_row: int) -> PackedInt32Array:
	if capacity <= 0 or count <= 0:
		return PackedInt32Array()
	return _rows_chars[_slot_index(logical_row)]


func get_row_fg(logical_row: int) -> PackedColorArray:
	if capacity <= 0 or count <= 0:
		return PackedColorArray()
	return _rows_fg[_slot_index(logical_row)]


func get_row_bg(logical_row: int) -> PackedColorArray:
	if capacity <= 0 or count <= 0:
		return PackedColorArray()
	return _rows_bg[_slot_index(logical_row)]


func get_row_attrs(logical_row: int) -> PackedByteArray:
	if capacity <= 0 or count <= 0:
		return PackedByteArray()
	return _rows_attrs[_slot_index(logical_row)]


func _slot_index(logical_row: int) -> int:
	var row := clampi(logical_row, 0, count - 1)
	return (_start + row) % _rows_chars.size()
