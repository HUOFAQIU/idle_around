extends Control

const TerminalIconsScript = preload("res://scripts/terminal/terminal_icons.gd")
const TerminalTuiScript = preload("res://scripts/terminal/terminal_tui.gd")
const TerminalStatusBarScript = preload("res://windows/Terminal/terminal_status_bar.gd")

const TYPING_TEXT := (
		"The quick brown fox jumps over the lazy dog. "
		+ "Terminals are grids of cells: ANSI SGR, Powerline pills, tables, trees, selection & scrollback. "
		+ "中文与 ASCII 混排同样严格对齐每个单元格。"
)
const TYPE_INTERVAL: float = 0.03
const PANEL_BG: String = "#11141c"
const PANEL_BORDER: String = "#2b3240"
const HOVER_FILL_COLOR: Color = Color(0.45, 0.84, 0.61, 0.20)
const HOVER_BORDER_COLOR: Color = Color(0.45, 0.84, 0.61, 0.85)

var _terminal: TerminalView
var _overlay: DebugOverlay
var _status_bar: TerminalStatusBarScript
var _grid_info_label: Label
var _hover_label: Label
var _grid_toggle: CheckBox
var _typing_timer: Timer
var _typing_index: int = 0


func _ready() -> void:
	_prepare_preview_window()
	_build_ui()
	await get_tree().process_frame
	if _terminal.buffer == null:
		await get_tree().process_frame
	_write_sample()
	_update_grid_info()


func _prepare_preview_window() -> void:
	var window := get_window()
	window.mode = Window.MODE_WINDOWED
	window.title = "Terminal Feature Showcase"
	window.borderless = false
	window.unresizable = false
	window.transparent = false
	var screen_size := DisplayServer.screen_get_size()
	var target := Vector2i(mini(1140, screen_size.x), mini(780, screen_size.y))
	window.size = target
	window.position = Vector2i((screen_size.x - target.x) >> 1, (screen_size.y - target.y) >> 1)


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = TerminalPalette.DEFAULT_BG_COLOR
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 10)
	margin.add_child(root_box)

	_build_preview_header(root_box)

	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", _make_frame_style())
	root_box.add_child(frame)

	_terminal = TerminalView.new()
	_terminal.font_size = 16
	_terminal.mouse_filter = Control.MOUSE_FILTER_STOP
	_terminal.focus_mode = Control.FOCUS_CLICK
	frame.add_child(_terminal)

	_overlay = DebugOverlay.new()
	_overlay.terminal = _terminal
	_overlay.show_grid = _grid_toggle.button_pressed
	_terminal.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_status_bar = TerminalStatusBarScript.new()
	root_box.add_child(_status_bar)
	_status_bar.setup(["特性总览", "表格/树形", "滚动历史"], "预览模式")
	_status_bar.tab_selected.connect(_on_status_tab_selected)

	_build_preview_footer(root_box)

	_typing_timer = Timer.new()
	_typing_timer.wait_time = TYPE_INTERVAL
	_typing_timer.timeout.connect(_on_typing_tick)
	add_child(_typing_timer)

	_grid_toggle.toggled.connect(_on_grid_toggled)
	_overlay.hover_changed.connect(_on_hover_changed)
	_terminal.resized.connect(_update_grid_info)
	_terminal.selection_copied.connect(_on_selection_copied)


func _build_preview_header(root_box: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_box.add_child(header)

	var title := Label.new()
	title.text = "IDLE AROUND // Terminal Showcase"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", TerminalPalette.color(2))
	header.add_child(title)

	var header_spacer := Control.new()
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)

	_grid_info_label = Label.new()
	_grid_info_label.add_theme_font_size_override("font_size", 13)
	_grid_info_label.add_theme_color_override("font_color", TerminalPalette.color(8))
	header.add_child(_grid_info_label)

	_grid_toggle = CheckBox.new()
	_grid_toggle.text = "显示网格"
	_grid_toggle.button_pressed = false
	header.add_child(_grid_toggle)


func _build_preview_footer(root_box: VBoxContainer) -> void:
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	root_box.add_child(footer)

	_hover_label = Label.new()
	_hover_label.text = "悬停格子：— · 左键拖选 + Ctrl+C/右键复制 · 滚轮回看历史"
	_hover_label.add_theme_font_size_override("font_size", 13)
	_hover_label.add_theme_color_override("font_color", TerminalPalette.color(8))
	_hover_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_hover_label)

	_add_button(footer, "特性总览", _write_sample)
	_add_button(footer, "表格/树形", _write_tui_demo)
	_add_button(footer, "打字演示", _start_typing_demo)
	_add_button(footer, "滚动测试", _run_scroll_test)
	_add_button(footer, "清空", _clear_terminal)
	_add_button(footer, "回到底部", _scroll_to_bottom)
	_add_button(footer, "退出预览", _quit_preview)


func _on_status_tab_selected(tab_index: int) -> void:
	if tab_index == 0:
		_write_sample()
	elif tab_index == 1:
		_write_tui_demo()
	else:
		_run_scroll_test()


func _reset_view() -> void:
	_stop_typing()
	_terminal.clear_selection()
	_terminal.set_spans([])
	_terminal.clear()


func _write_sample() -> void:
	_reset_view()
	if _status_bar != null:
		_status_bar.set_active_tab(0)
	var use_nerd := _terminal.has_nerd_font()
	var grid := _terminal.get_grid_size()
	var cell := _terminal.get_cell_size()
	var esc := String.chr(27)

	var header_segs: Array[Dictionary] = [
		{"text": " %s IDLE AROUND " % TerminalIconsScript.get_icon("slot", use_nerd), "bg": 4, "fg": 0},
		{"text": " %s NF:%s " % [TerminalIconsScript.get_icon("mod", use_nerd), "ON" if use_nerd else "FALLBACK"], "bg": 2, "fg": 0},
		{"text": " %dx%d · %.0fx%.0fpx " % [grid.x, grid.y, cell.x, cell.y], "bg": 5, "fg": 0},
	]
	_terminal.write_ansi_line(TerminalTuiScript.pills(header_segs, use_nerd))
	_terminal.write_line("")

	var big_span := TerminalSpan.new()
	big_span.row = 2
	big_span.col = 0
	big_span.rows = 2
	big_span.text = "SPAN 2x"
	big_span.style = _make_style(6, true)
	_terminal.set_spans([big_span])
	_terminal.write_ansi_line("                 " + TerminalTuiScript.fg(4, "跨行大字 Span + 中英文双宽对齐", true))
	_terminal.write_ansi_line("                 " + TerminalTuiScript.dim("支持鼠标左键拖选，Ctrl+C 或右键一键复制文本", true))
	_terminal.write_line("")

	_write_ansi_examples(esc)

	_write_palette_and_icons(use_nerd)

	_terminal.write_ansi_line(
			TerminalTuiScript.fg(4, "进度条  : ", true)
			+ "HP " + TerminalTuiScript.progress_bar(0.82, 12, 2) + "   "
			+ "CD " + TerminalTuiScript.progress_bar(0.45, 12, 4) + "   "
			+ "BOSS " + TerminalTuiScript.progress_bar(0.18, 12, 1)
	)
	_terminal.write_line("")

	_terminal.write_ansi_line(
			TerminalTuiScript.fg(2, TerminalIconsScript.get_icon("ok", use_nerd) + " OK ", true)
			+ "战斗系统就绪  "
			+ TerminalTuiScript.fg(3, TerminalIconsScript.get_icon("warn", use_nerd) + " WARN ", true)
			+ "未检测到 Nerd Font 时自动回退  "
			+ TerminalTuiScript.fg(1, TerminalIconsScript.get_icon("err", use_nerd) + " ERR ", true)
			+ "示例错误提示"
	)
	_terminal.write_line("")
	_terminal.write_ansi(
			TerminalTuiScript.fg(2, TerminalIconsScript.get_icon("prompt", true) + " ", true)
			+ "cursor blink ready · 点击底栏「1 表格/树形」查看结构化 TUI"
	)


func _write_ansi_examples(esc: String) -> void:
	_terminal.write_ansi_line(
			TerminalTuiScript.fg(4, "SGR 样式: ", true)
			+ "regular  "
			+ esc + "[1mbold" + esc + "[0m  "
			+ esc + "[3mitalic" + esc + "[0m  "
			+ esc + "[1;3mbold-italic" + esc + "[0m  "
			+ esc + "[2mdim" + esc + "[0m  "
			+ esc + "[4munderline" + esc + "[0m  "
			+ esc + "[9mstrike" + esc + "[0m  "
			+ esc + "[7mreverse" + esc + "[0m"
	)
	_terminal.write_ansi_line(
			TerminalTuiScript.fg(4, "色彩支持: ", true)
			+ esc + "[31mANSI16" + esc + "[0m  "
			+ esc + "[38;5;208m256色橙" + esc + "[0m  "
			+ esc + "[38;2;116;214;156mTrueColor薄荷" + esc + "[0m  "
			+ esc + "[38;2;198;160;246mTrueColor薰衣草" + esc + "[0m"
	)
	_terminal.write_line("")


func _write_palette_and_icons(use_nerd: bool) -> void:
	_terminal.write_ansi_line(TerminalTuiScript.fg(4, "16 色现代柔和调色板:", true))
	var swatch := TerminalStyle.new()
	for index in 16:
		swatch.bg = TerminalPalette.color(index)
		swatch.fg = swatch.bg
		_terminal.write_text("   ", swatch)
	_terminal.write_text("\n")
	var dim_style := _make_style(8)
	for index in 16:
		_terminal.write_text("%2d " % index, dim_style)
	_terminal.write_text("\n\n")

	var icon_keys: Array[String] = [
		"slot", "mod", "clock", "ok", "err", "warn",
		"soul", "monster", "vessel", "map", "stone", "item",
	]
	var icon_line := TerminalTuiScript.fg(4, "语义图标: ", true)
	for key in icon_keys:
		icon_line += "%s %s  " % [
			TerminalTuiScript.fg(6, TerminalIconsScript.get_icon(key, use_nerd)),
			TerminalTuiScript.dim(key),
		]
	_terminal.write_ansi_line(icon_line)
	_terminal.write_line("")


func _write_tui_demo() -> void:
	_reset_view()
	if _status_bar != null:
		_status_bar.set_active_tab(1)
	var use_nerd := _terminal.has_nerd_font()
	var segs: Array[Dictionary] = [
		{"text": " TerminalTui ", "bg": 4, "fg": 0},
		{"text": " Table + Tree Demo ", "bg": 2, "fg": 0},
	]
	_terminal.write_ansi_line(TerminalTuiScript.pills(segs, use_nerd))
	_terminal.write_line("")

	var sample_rows: Array[Dictionary] = [
		{"id": "core", "name": "官方基础内容", "enabled": true, "souls": 19, "monsters": 8, "stones": 3},
		{"id": "frost_ext", "name": "冰霜扩展包", "enabled": true, "souls": 4, "monsters": 2, "stones": 1},
		{"id": "legacy_pack", "name": "旧版实验包", "enabled": false, "souls": 0, "monsters": 1, "stones": 0},
	]
	_terminal.write_ansi_line(TerminalTuiScript.fg(4, "自动对齐彩色表格 (TerminalTui.table):", true))
	for line in TerminalTuiScript.table(sample_rows):
		_terminal.write_ansi_line(line)

	_terminal.write_line("")
	var sample_tree: Dictionary = {
		"save_slot_1": {
			"character": "兔人",
			"version": 3,
			"read_only": false,
			"stones": ["quantity_stone", "haste_stone"],
		},
		"vessel_0": {
			"id": "mei_you_deng_vessel",
			"souls": ["kong_lang_soul", "bi_lei_zhen_soul"],
		},
	}
	for line in TerminalTuiScript.tree(sample_tree, "层级树视图 (TerminalTui.tree)", use_nerd):
		_terminal.write_ansi_line(line)


func _run_scroll_test() -> void:
	_reset_view()
	if _status_bar != null:
		_status_bar.set_active_tab(2)
	for index in 48:
		var bar := TerminalTuiScript.progress_bar(
				float(index + 1) / 48.0,
				10,
				2 if index % 2 == 0 else 4
		)
		_terminal.write_ansi_line(
				TerminalTuiScript.dim("[%02d]" % index) + "  scrollback history line · 滚轮向上回看历史  " + bar
		)


func _start_typing_demo() -> void:
	_reset_view()
	_terminal.write_ansi(TerminalTuiScript.fg(2, TerminalIconsScript.get_icon("prompt", true) + " ", true))
	_typing_index = 0
	_typing_timer.start()


func _clear_terminal() -> void:
	_reset_view()


func _scroll_to_bottom() -> void:
	_terminal.scroll_to_bottom()


func _quit_preview() -> void:
	get_tree().quit()


func _stop_typing() -> void:
	if _typing_timer != null:
		_typing_timer.stop()
	_typing_index = 0


func _on_typing_tick() -> void:
	if _typing_index >= TYPING_TEXT.length():
		_typing_timer.stop()
		return
	_terminal.write_text(TYPING_TEXT.substr(_typing_index, 1))
	_typing_index += 1


func _on_grid_toggled(pressed: bool) -> void:
	_overlay.show_grid = pressed
	_overlay.queue_redraw()


func _on_hover_changed(cell: Vector2i) -> void:
	if cell.x < 0 or cell.y < 0:
		_hover_label.text = "悬停格子：— · 左键拖选 + Ctrl+C/右键复制 · 滚轮回看历史"
		return
	_hover_label.text = "悬停格子：行 %d / 列 %d" % [cell.y, cell.x]


func _on_selection_copied(copied_text: String) -> void:
	if _status_bar != null:
		_status_bar.set_status_text("已复制 %d 字" % copied_text.length(), TerminalPalette.color(6))


func _update_grid_info() -> void:
	if _terminal == null:
		return
	var grid := _terminal.get_grid_size()
	var cell := _terminal.get_cell_size()
	_grid_info_label.text = "%d x %d cells · %.0f x %.0f px" % [grid.x, grid.y, cell.x, cell.y]


func _add_button(parent: HBoxContainer, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)


func _make_frame_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.html(PANEL_BG)
	style.border_color = Color.html(PANEL_BORDER)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(12)
	return style


func _make_style(
		fg_index: int,
		bold: bool = false,
		underline: bool = false,
		reverse: bool = false
) -> TerminalStyle:
	var style := TerminalStyle.new()
	style.fg = TerminalPalette.color(fg_index)
	style.bold = bold
	style.underline = underline
	style.reverse = reverse
	return style


class DebugOverlay extends Control:
	signal hover_changed(cell: Vector2i)

	var terminal: TerminalView
	var show_grid: bool = false
	var hover_cell: Vector2i = Vector2i(-1, -1)


	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_exited.connect(_on_mouse_exited)
		if terminal != null:
			terminal.resized.connect(queue_redraw)


	func _gui_input(event: InputEvent) -> void:
		if not (event is InputEventMouseMotion):
			return
		var motion := event as InputEventMouseMotion
		var cell := terminal.cell_at_local_position(motion.position)
		if cell == hover_cell:
			return
		hover_cell = cell
		hover_changed.emit(hover_cell)
		queue_redraw()


	func _draw() -> void:
		if terminal == null:
			return
		var cell := terminal.get_cell_size()
		var grid := terminal.get_grid_size()
		if show_grid:
			var line_color := TerminalView.DEBUG_GRID_COLOR
			for col in range(grid.x + 1):
				var x := col * cell.x
				draw_line(Vector2(x, 0.0), Vector2(x, grid.y * cell.y), line_color)
			for row in range(grid.y + 1):
				var y := row * cell.y
				draw_line(Vector2(0.0, y), Vector2(grid.x * cell.x, y), line_color)
		if hover_cell.x >= 0 and hover_cell.y >= 0:
			var hover_rect := Rect2(
					Vector2(hover_cell.x * cell.x, hover_cell.y * cell.y),
					cell
			)
			draw_rect(hover_rect, HOVER_FILL_COLOR, true)
			draw_rect(hover_rect, HOVER_BORDER_COLOR, false, 1.0)


	func _on_mouse_exited() -> void:
		if hover_cell.x < 0 and hover_cell.y < 0:
			return
		hover_cell = Vector2i(-1, -1)
		hover_changed.emit(hover_cell)
		queue_redraw()
