class_name TerminalWindow
extends BaseWindow

const CommandRegistryScript: GDScript = preload("res://scripts/commands/command_registry.gd")
const CommandFormatter: GDScript = preload("res://scripts/commands/command_formatter.gd")

const WELCOME_TITLE: String = "IDLE AROUND // 终端"
const WELCOME_HINT: String = "输入 help 查看调试命令；输入时自动提示，Tab 补全。"
const COMPLETION_GAP: float = 2.0
const MAX_HISTORY_SIZE: int = 200
const TerminalIconsScript = preload("res://scripts/terminal/terminal_icons.gd")
const TerminalTuiScript = preload("res://scripts/terminal/terminal_tui.gd")
const TerminalStatusBarScript = preload("res://windows/Terminal/terminal_status_bar.gd")

var _welcomed: bool = false
var _pending_lines: PackedStringArray = PackedStringArray()
var _pending_style: TerminalStyle
var _has_pending_content: bool = false

var _history: PackedStringArray = PackedStringArray()
var _history_index: int = 0
var _suppress_completion_refresh: bool = false
var _completion_start: int = -1
var _completion_end: int = -1
var _ok_style: TerminalStyle
var _error_style: TerminalStyle
var _prompt_style: TerminalStyle
var _cmd_style: TerminalStyle
var _dim_style: TerminalStyle
var _status_bar: TerminalStatusBarScript

@onready var _layout: VBoxContainer = $Layout
@onready var terminal: TerminalView = $Layout/TerminalView
@onready var input: LineEdit = $Layout/Input
@onready var completion: CompletionPanel = $CompletionPanel


func _ready() -> void:
	super()
	title = "终端"
	_build_clear_button()
	_build_styles()
	_setup_input()
	_build_status_bar()
	_setup_completion()
	terminal.gui_input.connect(_on_terminal_gui_input)
	terminal.selection_copied.connect(_on_selection_copied)
	terminal.scroll_changed.connect(_on_scroll_changed)
	terminal.resized.connect(_try_write_welcome)
	_try_write_welcome()
	visibility_changed.connect(_on_visibility_changed)


func set_content(lines: PackedStringArray, style: TerminalStyle = null) -> void:
	if terminal.buffer == null:
		_pending_lines = lines.duplicate()
		_pending_style = style.duplicate_style() if style != null else null
		_has_pending_content = true
		return
	_has_pending_content = false
	terminal.set_content(lines, style)


func append_line(text: String, style: TerminalStyle = null) -> void:
	if terminal.buffer == null:
		_pending_lines.append(text)
		_pending_style = style.duplicate_style() if style != null else null
		_has_pending_content = true
		return
	terminal.append_line(text, style)


func submit_command(line: String) -> void:
	_hide_completion()
	var text := line.strip_edges()
	if text.is_empty():
		return
	if _history.is_empty() or _history[_history.size() - 1] != text:
		_history.append(text)
		if _history.size() > MAX_HISTORY_SIZE:
			_history.remove_at(0)
	_history_index = _history.size()
	input.clear()
	_write_powerline_prompt(text)
	var start_usec := Time.get_ticks_usec()
	var result: Dictionary = CommandRegistryScript.run(text)
	var elapsed_ms := float(Time.get_ticks_usec() - start_usec) / 1000.0
	if String(result.get("action", "")) == "clear":
		terminal.clear()
		_update_status_bar(true, elapsed_ms)
		input.grab_focus.call_deferred()
		return
	_write_result(result, elapsed_ms)
	_update_status_bar(bool(result.get("ok", false)), elapsed_ms)
	terminal.scroll_to_bottom()
	input.grab_focus()


func _build_clear_button() -> void:
	var clear_button := Button.new()
	clear_button.name = "ClearButton"
	clear_button.text = "清空"
	clear_button.tooltip_text = "清空终端输出"
	clear_button.custom_minimum_size = Vector2i(0, TITLE_BUTTON_SIZE.y)
	clear_button.pressed.connect(_on_clear_pressed)
	add_title_bar_button(clear_button)


func _on_clear_pressed() -> void:
	terminal.clear()
	input.grab_focus.call_deferred()


func _build_styles() -> void:
	_ok_style = TerminalStyle.new()
	_ok_style.fg = TerminalPalette.color(2)
	_ok_style.bold = true
	_error_style = TerminalStyle.new()
	_error_style.fg = TerminalPalette.color(1)
	_error_style.bold = true
	_prompt_style = TerminalStyle.new()
	_prompt_style.fg = TerminalPalette.color(2)
	_prompt_style.bold = true
	_cmd_style = TerminalStyle.new()
	_cmd_style.fg = TerminalPalette.color(15)
	_dim_style = TerminalStyle.new()
	_dim_style.fg = TerminalPalette.color(8)
	_dim_style.italic = true
	_dim_style.dim = true


func _setup_input() -> void:
	input.text_submitted.connect(submit_command)
	input.gui_input.connect(_on_input_gui_input)
	input.keep_editing_on_text_submit = true
	input.add_theme_font_size_override("font_size", terminal.font_size)
	var ui_font := terminal.get_ui_font()
	if ui_font != null:
		input.add_theme_font_override("font", ui_font)
	input.add_theme_color_override("font_color", TerminalPalette.DEFAULT_FG_COLOR)
	input.add_theme_color_override("font_placeholder_color", TerminalPalette.color(8))
	input.add_theme_color_override("caret_color", TerminalPalette.color(2))
	var normal := StyleBoxFlat.new()
	normal.bg_color = TerminalPalette.DEFAULT_BG_COLOR
	normal.border_color = TerminalPalette.color(8)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(4)
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = TerminalPalette.color(6)
	input.add_theme_stylebox_override("normal", normal)
	input.add_theme_stylebox_override("focus", focus)


func _setup_completion() -> void:
	completion.font = terminal.get_ui_font()
	completion.font_size = terminal.font_size
	completion.candidate_chosen.connect(_on_candidate_chosen)
	input.text_changed.connect(_on_input_text_changed)
	input.focus_exited.connect(_hide_completion)


func _write_powerline_prompt(command_text: String) -> void:
	var use_nerd := terminal.has_nerd_font()
	var segments: Array[Dictionary] = [
		{"text": " %s %s " % [TerminalIconsScript.get_icon("slot", use_nerd), _session_badge_text()], "bg": 4, "fg": 0},
		{
			"text": " %s %d mod " % [TerminalIconsScript.get_icon("mod", use_nerd), ModLoader.get_load_order().size()],
			"bg": 2,
			"fg": 0,
		},
		{
			"text": " %s %s " % [TerminalIconsScript.get_icon("clock", use_nerd), Time.get_time_string_from_system()],
			"bg": 5,
			"fg": 0,
		},
	]
	terminal.write_ansi_line(TerminalTuiScript.pills(segments, use_nerd, use_nerd))
	terminal.write_text(TerminalIconsScript.get_icon("prompt", use_nerd) + " ", _prompt_style)
	terminal.write_line(command_text, _cmd_style)


func _session_badge_text() -> String:
	var slot := SaveManager.get_active_slot()
	if slot < 0:
		return "无存档"
	var player := SaveManager.get_player_data()
	var char_name := String(player.get("display_name", ""))
	if char_name.is_empty():
		return "槽%d" % (slot + 1)
	return "槽%d·%s" % [slot + 1, char_name]


func _build_status_bar() -> void:
	if _layout == null:
		return
	_status_bar = TerminalStatusBarScript.new()
	_status_bar.name = "StatusBar"
	_layout.add_child(_status_bar)
	_status_bar.setup(["终端"], _session_badge_text(), terminal.get_ui_font())
	_status_bar.tick_requested.connect(_on_status_tick)


func _on_status_tick() -> void:
	if _status_bar != null:
		_status_bar.set_session_text(_session_badge_text())


func _on_selection_copied(copied_text: String) -> void:
	if _status_bar != null:
		_status_bar.set_status_text("已复制 %d 字" % copied_text.length(), TerminalPalette.color(6))


func _on_scroll_changed(offset: int) -> void:
	if _status_bar != null:
		_status_bar.set_scroll_offset(offset)


func _update_status_bar(ok: bool, elapsed_ms: float) -> void:
	if _status_bar == null:
		return
	_status_bar.set_session_text(_session_badge_text())
	_status_bar.refresh_clock()
	_status_bar.set_status_text(
			"%s %.1fms" % ["✓" if ok else "✗", elapsed_ms],
			TerminalPalette.color(2) if ok else TerminalPalette.color(1)
	)


func _write_result(result: Dictionary, elapsed_ms: float) -> void:
	var timing := " (%.1fms)" % elapsed_ms
	if not bool(result.get("ok", false)):
		var lines := String(result.get("error", "未知错误")).split("\n")
		for index in lines.size():
			if index == 0:
				terminal.write_text("✗ ERR ", _error_style)
				terminal.write_text(lines[index], _error_style)
				terminal.write_line(timing, _dim_style)
			else:
				terminal.write_line(lines[index], _error_style)
		return
	var value: Variant = result.get("value", null)
	if value is String:
		for line in String(value).split("\n"):
			terminal.write_line(line)
		return
	if value == null:
		terminal.write_text("✓ OK", _ok_style)
		terminal.write_line(timing, _dim_style)
		return
	if value is bool or value is int or value is float:
		terminal.write_text("✓ OK " + str(value), _ok_style)
		terminal.write_line(timing, _dim_style)
		return
	terminal.write_text("✓ OK", _ok_style)
	terminal.write_line(timing, _dim_style)
	terminal.write_ansi_lines(CommandFormatter.format_ansi(value, terminal.has_nerd_font()))


func _on_input_gui_input(event: InputEvent) -> void:
	if _copy_terminal_selection(event):
		return
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.pressed:
		_hide_completion()
		if mouse.button_index == MOUSE_BUTTON_LEFT and not input.has_focus():
			input.grab_focus.call_deferred()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if key.keycode in [KEY_LEFT, KEY_RIGHT, KEY_HOME, KEY_END]:
		_hide_completion()
		return
	_handle_completion_key(key)


func _handle_completion_key(key: InputEventKey) -> void:
	match key.keycode:
		KEY_TAB:
			_handle_tab()
		KEY_UP, KEY_DOWN:
			var direction := -1 if key.keycode == KEY_UP else 1
			if completion.is_open():
				completion.move_selection(direction)
			else:
				_navigate_history(direction)
		KEY_ESCAPE:
			if not completion.is_open():
				return
			_hide_completion()
		_:
			return
	input.accept_event()


func _copy_terminal_selection(event: InputEvent) -> bool:
	var key_ev := event as InputEventKey
	if key_ev != null and key_ev.pressed and key_ev.ctrl_pressed:
		if key_ev.keycode == KEY_C and not input.has_selection() and terminal.has_selection():
			terminal.copy_selection()
			get_viewport().set_input_as_handled()
			return true
	return false


func _handle_tab() -> void:
	if completion.is_open():
		_accept_completion()
		return
	var result: Dictionary = CommandRegistryScript.complete(input.text, input.caret_column)
	if not bool(result.get("ok", false)):
		return
	var candidates: PackedStringArray = result.get("candidates", PackedStringArray())
	if candidates.is_empty():
		return
	if candidates.size() == 1:
		_apply_completion(result, candidates[0])
		return
	var common: String = String(result.get("common_prefix", ""))
	var prefix: String = String(result.get("prefix", ""))
	if common.length() > prefix.length():
		_replace_token(result, common)
	var refreshed: Dictionary = CommandRegistryScript.complete(input.text, input.caret_column)
	if not bool(refreshed.get("ok", false)):
		return
	_show_completion(refreshed)


func _show_completion(result: Dictionary) -> void:
	var candidates: PackedStringArray = result.get("candidates", PackedStringArray())
	if candidates.is_empty():
		_hide_completion()
		return
	_completion_start = int(result.get("start", -1))
	_completion_end = int(result.get("end", -1))
	completion.show_candidates(candidates, input.size.x, _completion_hint(result))
	_position_completion()
	completion.move_to_front()


func _position_completion() -> void:
	var parent := completion.get_parent() as Control
	if parent == null:
		return
	var input_top := parent.make_canvas_position_local(input.get_global_rect().position)
	var target_y: float = input_top.y - completion.size.y - COMPLETION_GAP
	completion.position = Vector2(input_top.x, maxf(target_y, 0.0))


func _accept_completion() -> void:
	var candidate: String = completion.selected_text()
	if candidate.is_empty():
		_hide_completion()
		return
	var result: Dictionary = CommandRegistryScript.complete(input.text, input.caret_column)
	if not _can_accept(result, candidate):
		_hide_completion()
		return
	_apply_completion(result, candidate)


func _apply_completion(result: Dictionary, candidate: String) -> void:
	_hide_completion()
	var start := int(result.get("start", 0))
	var end := int(result.get("end", start))
	var text := input.text
	var tail := text.substr(end)
	var suffix := "" if not tail.is_empty() else " "
	_suppress_completion_refresh = true
	input.text = text.substr(0, start) + candidate + suffix + tail
	input.caret_column = start + candidate.length() + suffix.length()
	_suppress_completion_refresh = false
	_refresh_completion()


func _replace_token(result: Dictionary, replacement: String) -> void:
	var start := int(result.get("start", 0))
	var end := int(result.get("end", start))
	var text := input.text
	_suppress_completion_refresh = true
	input.text = text.substr(0, start) + replacement + text.substr(end)
	input.caret_column = start + replacement.length()
	_suppress_completion_refresh = false


func _on_candidate_chosen(candidate: String) -> void:
	var result: Dictionary = CommandRegistryScript.complete(input.text, input.caret_column)
	if not _can_accept(result, candidate):
		_hide_completion()
		return
	_apply_completion(result, candidate)


func _on_input_text_changed(_new_text: String) -> void:
	if _suppress_completion_refresh:
		return
	_refresh_completion()


func _refresh_completion() -> void:
	if input.text.is_empty():
		_hide_completion()
		return
	var result: Dictionary = CommandRegistryScript.complete(input.text, input.caret_column)
	if not bool(result.get("ok", false)):
		_hide_completion()
		return
	var candidates: PackedStringArray = result.get("candidates", PackedStringArray())
	if candidates.is_empty() or _is_exact_single(result):
		_hide_completion()
		return
	_show_completion(result)


func _can_accept(result: Dictionary, candidate: String) -> bool:
	if not bool(result.get("ok", false)):
		return false
	if int(result.get("start", -1)) != _completion_start:
		return false
	if int(result.get("end", -1)) != _completion_end:
		return false
	var candidates: PackedStringArray = result.get("candidates", PackedStringArray())
	return candidates.has(candidate)


func _is_exact_single(result: Dictionary) -> bool:
	var candidates: PackedStringArray = result.get("candidates", PackedStringArray())
	return candidates.size() == 1 and candidates[0] == String(result.get("prefix", ""))


func _completion_hint(result: Dictionary) -> String:
	var usage := String(result.get("usage", ""))
	var summary := String(result.get("summary", ""))
	if usage.is_empty():
		return summary
	if summary.is_empty():
		return usage
	return "%s — %s" % [usage, summary]


func _hide_completion() -> void:
	_completion_start = -1
	_completion_end = -1
	completion.hide_panel()


func _navigate_history(delta: int) -> void:
	if _history.is_empty():
		return
	_hide_completion()
	_history_index = clampi(_history_index + delta, 0, _history.size())
	_suppress_completion_refresh = true
	input.text = "" if _history_index == _history.size() else _history[_history_index]
	_suppress_completion_refresh = false
	input.caret_column = input.text.length()


func on_panel_activated() -> void:
	if visible and is_instance_valid(input):
		input.grab_focus.call_deferred()


func _on_terminal_gui_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		input.grab_focus.call_deferred()


func _on_visibility_changed() -> void:
	if visible:
		input.grab_focus.call_deferred()
	else:
		_hide_completion()


func _try_write_welcome() -> void:
	if _welcomed or terminal.buffer == null:
		return
	_welcomed = true
	if _has_pending_content:
		var lines := _pending_lines
		var style := _pending_style
		_pending_lines = PackedStringArray()
		_pending_style = null
		_has_pending_content = false
		terminal.set_content(lines, style)
		return
	var title_style := TerminalStyle.new()
	title_style.fg = TerminalPalette.color(10)
	title_style.bold = true
	terminal.write_line(WELCOME_TITLE, title_style)
	terminal.write_line(WELCOME_HINT)
	terminal.write_line("")
