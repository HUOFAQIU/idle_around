class_name InfoWindow
extends BaseWindow

const MAX_LOG_LINES: int = 500

static var instance : InfoWindow

var _lines : PackedStringArray = PackedStringArray()
var _colors : PackedColorArray = PackedColorArray()
var _needs_rebuild : bool = true
var _reused_style : TerminalStyle = TerminalStyle.new()

@onready var log_terminal : TerminalView = $LogPanel/LogTerminal


func _ready() -> void:
	super()
	instance = self
	title = "战斗信息"
	log_terminal.scrollback_lines = MAX_LOG_LINES
	log_terminal.resized.connect(_on_terminal_resized)
	visibility_changed.connect(_on_visibility_changed)


func append_line(line: String, color: String = "white") -> void:
	var fg := Color.from_string(color, Color.WHITE)
	_lines.append(line)
	_colors.append(fg)
	while _lines.size() > MAX_LOG_LINES:
		_lines.remove_at(0)
		_colors.remove_at(0)
	if not _can_render():
		_needs_rebuild = true
		return
	if _needs_rebuild:
		_rebuild_log()
	else:
		_write_line(line, fg)


func clear_log() -> void:
	_lines.clear()
	_colors.clear()
	_needs_rebuild = false
	if log_terminal.buffer != null:
		log_terminal.clear()


func get_log_text() -> String:
	if _lines.is_empty():
		return ""
	return "\n".join(_lines) + "\n"


func toggle() -> void:
	if visible:
		hide()
		return
	_needs_rebuild = true
	_open_window()
	if _needs_rebuild:
		_rebuild_log()


func _on_terminal_resized() -> void:
	if _needs_rebuild:
		_rebuild_log()


func _on_visibility_changed() -> void:
	if visible and _needs_rebuild:
		_rebuild_log()


func _can_render() -> bool:
	return visible and log_terminal.buffer != null


func _rebuild_log() -> void:
	if not _can_render():
		return
	log_terminal.clear()
	var buf := log_terminal.buffer
	for i in _lines.size():
		_reused_style.fg = _colors[i]
		buf.write_line(_lines[i], _reused_style)
	log_terminal.scroll_to_bottom()
	_needs_rebuild = false


func _write_line(text: String, color: Color) -> void:
	_reused_style.fg = color
	log_terminal.write_line(text, _reused_style)
