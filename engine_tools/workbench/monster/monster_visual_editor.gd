class_name MonsterVisualEditor
extends VBoxContainer

signal visual_scale_changed(value: float)
signal hit_height_changed(value: float)
signal debris_color_changed(color: Color)
signal reset_visual_requested
signal dirty_changed
signal status_changed(msg: String, is_warn: bool)

var _stage: WorkbenchStage
var _monster: MonsterData
var _syncing_ui: bool = false

var _scale_slider: HSlider
var _scale_val: Label
var _hit_slider: HSlider
var _hit_val: Label
var _top_height_lbl: Label
var _debris_picker: ColorPickerButton
var _manual_u_slider: HSlider
var _manual_u_val: Label
var _phase_label: Label

var _anim_section: WorkbenchSection
var _hop_check: CheckBox
var _flash_picker: ColorPickerButton
var _curve_status_lbl: Label
var _anim_sliders: Dictionary = {}
var _anim_val_labels: Dictionary = {}


func setup(stage: WorkbenchStage) -> void:
	_stage = stage
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)

	_add_visual_controls()
	_add_debris_controls()
	_add_preview_controls()

	add_child(HSeparator.new())
	_anim_section = WorkbenchSection.new("动画参数 (UnitAnimConfig)", false, "默认")
	add_child(_anim_section)
	var anim_box := _anim_section.content
	_add_animation_sliders(anim_box)
	_add_flash_controls(anim_box)
	_add_curve_controls(anim_box)


func step_ui() -> void:
	if _phase_label != null and _stage != null:
		_phase_label.text = _stage.current_attack_phase_label()


func sync_from_player(ch: CharacterDefinition) -> void:
	_monster = null
	_syncing_ui = true
	_scale_slider.value = ch.profile.visual_scale
	_scale_val.text = "%.2f" % ch.profile.visual_scale
	_hit_slider.editable = false
	_hit_slider.value = 0.85
	_hit_val.text = "0.85"
	_debris_picker.disabled = true
	_syncing_ui = false
	refresh_top_height_label()


func sync_from_monster(m: MonsterData) -> void:
	_monster = m
	if m == null:
		return
	_hit_slider.editable = true
	_debris_picker.disabled = false
	_syncing_ui = true
	_scale_slider.value = m.visual_scale
	_scale_val.text = "%.2f" % m.visual_scale
	_hit_slider.value = m.hit_height
	_hit_val.text = "%.2f" % m.hit_height
	_debris_picker.color = m.debris_color

	var cfg := _stage.active_anim_config()
	_hop_check.button_pressed = cfg.hop_move_sync
	_flash_picker.color = cfg.flash_color
	for prop_name in _anim_sliders.keys():
		var val := float(cfg.get(prop_name))
		(_anim_sliders[prop_name] as HSlider).value = val
		(_anim_val_labels[prop_name] as Label).text = "%.2f" % val
	_manual_u_slider.value = cfg.attack_impact_u
	_manual_u_val.text = "%.2f" % cfg.attack_impact_u
	_refresh_curve_status(cfg)
	_syncing_ui = false
	refresh_top_height_label()
	if _anim_section != null:
		var has_custom := m.anim_config != null
		_anim_section.set_badge(
				"已自定义" if has_custom else "默认",
				WorkbenchTheme.WARN_COLOR if has_custom else WorkbenchTheme.MUTED_COLOR
		)


func refresh_top_height_label() -> void:
	if _top_height_lbl == null or _stage == null:
		return
	var top_h := _stage.get_mesh_top_height()
	if top_h <= 0.001:
		_top_height_lbl.text = "模型顶高: 未绑定 3D 模型"
		return
	var hh := _monster.hit_height if _monster != null else 0.85
	var pct := roundi(hh / top_h * 100.0)
	_top_height_lbl.text = "模型头顶最高点: %.2f m（受击高度占 %d%%）" % [top_h, pct]


func _add_visual_controls() -> void:
	var vis_header := HBoxContainer.new()
	add_child(vis_header)
	var vis_title := Label.new()
	vis_title.text = "3D 表现标定"
	vis_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vis_title.add_theme_font_size_override("font_size", 14)
	vis_title.add_theme_color_override("font_color", MonsterStatsEditor.TITLE_COLOR)
	vis_header.add_child(vis_title)
	var reset_vis_btn := Button.new()
	reset_vis_btn.text = "重置"
	reset_vis_btn.tooltip_text = "将视觉缩放与受击高度恢复为默认值（保留碎块颜色）"
	reset_vis_btn.pressed.connect(func() -> void: reset_visual_requested.emit())
	vis_header.add_child(reset_vis_btn)

	var scale_pair := MonsterStatsEditor.add_slider_row(
			self,
			"视觉缩放",
			WorkbenchTheme.NumericRange.new(0.2, 6.0, 0.05),
		func(v: float) -> void:
			if not _syncing_ui:
				visual_scale_changed.emit(v)
	)
	_scale_slider = scale_pair[0] as HSlider
	_scale_val = scale_pair[1] as Label

	var hit_pair := MonsterStatsEditor.add_slider_row(
			self,
			"受击高度 (m)",
			WorkbenchTheme.NumericRange.new(0.1, 4.0, 0.05),
		func(v: float) -> void:
			if not _syncing_ui and _monster != null:
				hit_height_changed.emit(v)
	)
	_hit_slider = hit_pair[0] as HSlider
	_hit_val = hit_pair[1] as Label

	_top_height_lbl = Label.new()
	_top_height_lbl.add_theme_font_size_override("font_size", 12)
	_top_height_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.92, 0.95))
	_top_height_lbl.text = "模型顶高: -"
	add_child(_top_height_lbl)


func _add_debris_controls() -> void:
	var debris_row := HBoxContainer.new()
	debris_row.add_theme_constant_override("separation", 6)
	add_child(debris_row)
	var d_lbl := Label.new()
	d_lbl.text = "碎块颜色"
	d_lbl.custom_minimum_size = Vector2(96, 0)
	debris_row.add_child(d_lbl)
	_debris_picker = ColorPickerButton.new()
	_debris_picker.custom_minimum_size = Vector2(64, 24)
	_debris_picker.color_changed.connect(func(c: Color) -> void:
		if not _syncing_ui and _monster != null:
			debris_color_changed.emit(c)
	)
	debris_row.add_child(_debris_picker)

	var shatter_btn := Button.new()
	shatter_btn.text = "模拟死亡"
	shatter_btn.tooltip_text = "隐藏本体并触发碎块爆散、击杀音效与震屏，约 1.1 秒后自动重生"
	shatter_btn.pressed.connect(func() -> void: _stage.trigger_shatter())
	debris_row.add_child(shatter_btn)

	var flash_btn := Button.new()
	flash_btn.text = "受击闪白"
	flash_btn.pressed.connect(func() -> void: _stage.trigger_hit_flash())
	debris_row.add_child(flash_btn)


func _add_preview_controls() -> void:
	add_child(HSeparator.new())
	var preview_sec := WorkbenchSection.new("攻击动作预览", false, "Space 挥砍")
	add_child(preview_sec)
	var preview_box := preview_sec.content

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 4)
	preview_box.add_child(mode_row)
	for pair in [
			["待机", WorkbenchStage.AnimMode.IDLE],
			["移动", WorkbenchStage.AnimMode.MOVE],
			["循环攻", WorkbenchStage.AnimMode.ATTACK_LOOP],
			["单次攻", WorkbenchStage.AnimMode.SINGLE_ATTACK],
	]:
		var btn := Button.new()
		btn.text = String(pair[0])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var m_val: WorkbenchStage.AnimMode = pair[1]
		btn.pressed.connect(func() -> void: _stage.set_anim_mode(m_val))
		mode_row.add_child(btn)

	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 4)
	preview_box.add_child(spd_row)
	var spd_lbl := Label.new()
	spd_lbl.text = "播放倍率"
	spd_lbl.custom_minimum_size = Vector2(76, 0)
	spd_row.add_child(spd_lbl)
	for s_val in [0.25, 0.5, 1.0]:
		var sb := Button.new()
		sb.text = "%sx" % str(s_val)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rate: float = s_val
		sb.pressed.connect(func() -> void: _stage.set_time_scale(rate))
		spd_row.add_child(sb)

	var u_pair := MonsterStatsEditor.add_slider_row(
			preview_box,
			"手动攻击 u",
			WorkbenchTheme.NumericRange.new(0.0, 1.0, 0.01),
		func(v: float) -> void:
			if not _syncing_ui:
				_stage.set_manual_u(v)
	)
	_manual_u_slider = u_pair[0] as HSlider
	_manual_u_val = u_pair[1] as Label

	_phase_label = Label.new()
	_phase_label.text = "待机 / 间隔"
	_phase_label.add_theme_color_override("font_color", MonsterStatsEditor.FRIEND_COLOR)
	preview_box.add_child(_phase_label)


func _add_animation_sliders(anim_box: VBoxContainer) -> void:
	_hop_check = CheckBox.new()
	_hop_check.text = "跳跃同步位移 (hop_move_sync)"
	_hop_check.toggled.connect(func(on: bool) -> void:
		if _syncing_ui:
			return
		var cfg := _ensure_anim_config()
		if cfg != null:
			cfg.hop_move_sync = on
			dirty_changed.emit()
	)
	anim_box.add_child(_hop_check)

	var anim_specs: Array[Array] = [
		["move_phase_scale", "移动相位倍率", 0.5, 10.0, 0.05],
		["attack_speed", "攻击速率", 0.4, 6.0, 0.05],
		["attack_impact_u", "命中判定帧 u", 0.1, 0.9, 0.01],
		["flash_decay", "闪白衰减", 1.0, 15.0, 0.1],
		["move_amp", "移动幅度", 0.0, 3.0, 0.05],
		["move_freq", "移动频率", 0.2, 3.0, 0.05],
		["idle_sway", "待机呼吸", 0.0, 3.0, 0.05],
		["attack_windup", "蓄力结束 u", 0.1, 0.6, 0.01],
		["attack_strike", "爆发结束 u", 0.3, 0.95, 0.01],
		["attack_lunge", "前扑幅度", 0.0, 3.0, 0.05],
		["flash_intensity", "闪光强度", 0.0, 2.5, 0.05],
	]
	for spec in anim_specs:
		var prop_name := String(spec[0])
		var pair := MonsterStatsEditor.add_slider_row(
				anim_box,
				String(spec[1]),
				WorkbenchTheme.NumericRange.new(float(spec[2]), float(spec[3]), float(spec[4])),
			func(v: float) -> void:
				if _syncing_ui:
					return
				var cfg := _ensure_anim_config()
				if cfg != null:
					cfg.set(prop_name, v)
					_stage.refresh_visuals()
					dirty_changed.emit()
		)
		_anim_sliders[prop_name] = pair[0]
		_anim_val_labels[prop_name] = pair[1]


func _add_flash_controls(anim_box: VBoxContainer) -> void:
	var f_row := HBoxContainer.new()
	f_row.add_theme_constant_override("separation", 6)
	anim_box.add_child(f_row)
	var f_lbl := Label.new()
	f_lbl.text = "受击闪光色"
	f_lbl.custom_minimum_size = Vector2(96, 0)
	f_row.add_child(f_lbl)
	_flash_picker = ColorPickerButton.new()
	_flash_picker.custom_minimum_size = Vector2(64, 24)
	_flash_picker.color_changed.connect(func(c: Color) -> void:
		if _syncing_ui:
			return
		var cfg := _ensure_anim_config()
		if cfg != null:
			cfg.flash_color = c
			_stage.refresh_visuals()
			dirty_changed.emit()
	)
	f_row.add_child(_flash_picker)

	var reset_btn := Button.new()
	reset_btn.text = "恢复默认动画"
	reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_btn.pressed.connect(_on_reset_anim_pressed)
	f_row.add_child(reset_btn)


func _add_curve_controls(anim_box: VBoxContainer) -> void:
	_curve_status_lbl = Label.new()
	_curve_status_lbl.text = "自定义曲线: 0/12（可在 Inspector 编辑 *_anim.tres）"
	_curve_status_lbl.add_theme_font_size_override("font_size", 12)
	_curve_status_lbl.add_theme_color_override("font_color", MonsterStatsEditor.SUB_COLOR)
	anim_box.add_child(_curve_status_lbl)

	var curve_row := HBoxContainer.new()
	curve_row.add_theme_constant_override("separation", 6)
	anim_box.add_child(curve_row)

	var gen_curves_btn := Button.new()
	gen_curves_btn.text = "生成默认曲线"
	gen_curves_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gen_curves_btn.pressed.connect(func() -> void:
		var cfg := _ensure_anim_config()
		if cfg == null:
			return
		cfg.populate_default_curves()
		_refresh_curve_status(cfg)
		_stage.refresh_visuals()
		dirty_changed.emit()
		status_changed.emit("已写入默认动画曲线到 UnitAnimConfig", false)
	)
	curve_row.add_child(gen_curves_btn)

	var clear_curves_btn := Button.new()
	clear_curves_btn.text = "清除自定义曲线"
	clear_curves_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clear_curves_btn.pressed.connect(func() -> void:
		var cfg := _ensure_anim_config()
		if cfg == null:
			return
		cfg.clear_custom_curves()
		_refresh_curve_status(cfg)
		_stage.refresh_visuals()
		dirty_changed.emit()
		status_changed.emit("已清除自定义曲线并回退公式采样", false)
	)
	curve_row.add_child(clear_curves_btn)


func _ensure_anim_config() -> UnitAnimConfig:
	if _monster == null:
		return null
	if _monster.anim_config == null:
		_monster.anim_config = UnitAnimConfig.new()
	return _monster.anim_config


func _on_reset_anim_pressed() -> void:
	if _monster == null:
		return
	var def := UnitAnimConfig.new()
	var cfg := _ensure_anim_config()
	cfg.move_phase_scale = def.move_phase_scale
	cfg.hop_move_sync = def.hop_move_sync
	cfg.attack_speed = def.attack_speed
	cfg.attack_impact_u = def.attack_impact_u
	cfg.flash_decay = def.flash_decay
	cfg.move_amp = def.move_amp
	cfg.move_freq = def.move_freq
	cfg.idle_sway = def.idle_sway
	cfg.attack_windup = def.attack_windup
	cfg.attack_strike = def.attack_strike
	cfg.attack_lunge = def.attack_lunge
	cfg.flash_color = def.flash_color
	cfg.flash_intensity = def.flash_intensity
	cfg.clear_custom_curves()
	sync_from_monster(_monster)
	_stage.refresh_visuals()
	dirty_changed.emit()


func _refresh_curve_status(cfg: UnitAnimConfig) -> void:
	if _curve_status_lbl == null:
		return
	var cnt := cfg.custom_curve_count() if cfg != null else 0
	_curve_status_lbl.text = "自定义曲线: %d/12（可在 Inspector 编辑 *_anim.tres）" % cnt
