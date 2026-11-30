@tool
extends RefCounted

const SOUL_TYPES: Array[StringName] = [
	&"Soul.types.Wolf",
	&"Soul.types.Animal",
	&"Soul.types.Weapon",
	&"Soul.types.Tool",
	&"Soul.types.Slime",
]

const POSITION_LABELS: Array[String] = [
	"不限位置 (ANY)",
	"自身 (SELF)",
	"其他魂灵 (OTHER)",
	"左右相邻 (ADJACENT)",
	"左侧紧邻 (LEFT)",
	"右侧紧邻 (RIGHT)",
	"同魂器内 (SAME_VESSEL)",
	"跨魂器 (DIFFERENT_VESSEL)",
]

const COMPARE_LABELS: Array[String] = [
	"至少 (≥)",
	"至多 (≤)",
	"恰好 (=)",
]

const PRIORITY_LABELS: Array[String] = [
	"HIGH (高)",
	"MEDIUM (中)",
	"LOW (低)",
]

const VERB_LABELS: Array[String] = [
	"造成伤害 (DEAL_DAMAGE)",
	"施加灼烧 (APPLY_BURN)",
	"施加剧毒 (APPLY_POISON)",
	"获得护盾 (GAIN_SHIELD)",
	"治疗 (HEAL)",
	"施加再生 (APPLY_REGEN)",
	"冻结单位 (FREEZE_UNIT)",
	"施加迅捷 (APPLY_SWIFT)",
	"施加迟缓 (APPLY_SLUGGISH)",
	"魂灵加速 (HASTE_SOUL)",
	"魂灵减速 (SLOW_SOUL)",
	"魂灵冻结 (FREEZE_SOUL)",
	"魂灵充能 (CHARGE_SOUL)",
	"修改魂灵属性 (MODIFY_SOUL_ATTR)",
	"自定义效果 (GRANT_UNIT_EFFECT)",
]

const UNIT_TARGET_LABELS: Array[String] = [
	"事件目标 (EVENT_TARGET)",
	"自身 (SELF)",
	"随机敌人 (RANDOM_ENEMY)",
	"重复随机敌人 (REPEAT_ENEMY)",
	"最残血友方 (LOWEST_HP_ALLY)",
	"最近敌人 (NEAREST_ENEMY)",
	"全体敌人 (ALL_ENEMIES)",
	"全体友方 (ALL_ALLIES)",
	"最残血敌人 (LOWEST_HP_ENEMY)",
]

const AURA_OP_LABELS: Array[String] = [
	"STAGE 1 · 加值 (ADD)",
	"STAGE 2 · 倍率 (MUL)",
	"STAGE 3 · 派生 (DERIVED)",
]

const DERIVED_SOURCE_LABELS: Array[String] = [
	"宿主属性 (SELF_ATTR)",
	"目标自身属性 (TARGET_ATTR)",
	"棋盘魂灵计数 (BOARD_COUNT)",
]

const ROUND_LABELS: Array[String] = [
	"不取整 (NONE)",
	"向下取整 (FLOOR)",
	"四舍五入 (ROUND)",
	"向上取整 (CEIL)",
]


static func make_card(accent: Color, bg: Color = Color(0.145, 0.165, 0.212, 1.0)) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = accent
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", style)
	return panel


static func make_badge(text: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.modulate = color
	return lbl


static func build_ability_list_editor(
	parent: VBoxContainer,
	abilities: Array[SoulAbility],
	on_rebuild: Callable,
	on_changed: Callable,
	header_text: String = "",
	on_assign: Callable = Callable()
) -> void:
	if not header_text.is_empty():
		var h := Label.new()
		h.text = header_text
		h.add_theme_font_size_override("font_size", 14)
		parent.add_child(h)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	parent.add_child(bar)

	var add_active := Button.new()
	add_active.text = "+ 主动能力 (ON_USE)"
	add_active.pressed.connect(func() -> void:
		var act := SoulAction.new()
		act.verb = SoulAction.Verb.DEAL_DAMAGE
		act.amount_attr = SoulAttrKeys.DAMAGE
		act.unit_target_mode = SoulAction.UnitTargetMode.LOWEST_HP_ENEMY
		var ab := SoulAbility.new()
		ab.ability_name = "主动释放"
		var trigs: Array[StringName] = [SoulAbility.TRIGGER_ON_USE]
		ab.triggers = trigs
		var acts: Array[SoulAction] = [act]
		ab.actions = acts
		var empty_pr: Array[BoardPrereq] = []
		ab.prereqs = empty_pr
		if on_assign.is_valid():
			var next: Array[SoulAbility] = abilities.duplicate()
			next.append(ab)
			on_assign.call(next)
		else:
			abilities.append(ab)
		on_rebuild.call()
		on_changed.call()
	)
	bar.add_child(add_active)

	var add_reactive := Button.new()
	add_reactive.text = "+ 被动触发能力 (REACTIVE)"
	add_reactive.pressed.connect(func() -> void:
		var act := SoulAction.new()
		act.verb = SoulAction.Verb.CHARGE_SOUL
		act.flat_amount = 0.5
		var ab := SoulAbility.new()
		ab.ability_name = "触发能力"
		var trigs: Array[StringName] = [GameplayTags.Event_Combat_SoulUsed]
		ab.triggers = trigs
		var acts: Array[SoulAction] = [act]
		ab.actions = acts
		var empty_pr: Array[BoardPrereq] = []
		ab.prereqs = empty_pr
		if on_assign.is_valid():
			var next: Array[SoulAbility] = abilities.duplicate()
			next.append(ab)
			on_assign.call(next)
		else:
			abilities.append(ab)
		on_rebuild.call()
		on_changed.call()
	)
	bar.add_child(add_reactive)

	if abilities.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "（当前无能力条目）"
		empty_lbl.modulate = Color(0.65, 0.70, 0.78)
		parent.add_child(empty_lbl)
		return

	for i in range(abilities.size()):
		var ab := abilities[i]
		if ab == null:
			continue
		_build_ability_card(parent, abilities, i, ab, on_rebuild, on_changed, on_assign)


static func _build_ability_card(
	parent: VBoxContainer,
	abilities: Array[SoulAbility],
	index: int,
	ab: SoulAbility,
	on_rebuild: Callable,
	on_changed: Callable,
	on_assign: Callable = Callable()
) -> void:
	var card := make_card(Color(0.88, 0.68, 0.28, 1.0))
	parent.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	head.add_child(make_badge("ABILITY #%d" % (index + 1), Color(0.96, 0.78, 0.36)))

	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "能力名称"
	name_edit.text = ab.ability_name
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(v: String) -> void:
		ab.ability_name = v
		on_changed.call()
	)
	head.add_child(name_edit)

	var prio_opt := OptionButton.new()
	for p_idx in range(PRIORITY_LABELS.size()):
		prio_opt.add_item(PRIORITY_LABELS[p_idx], p_idx)
	prio_opt.select(clampi(int(ab.priority), 0, PRIORITY_LABELS.size() - 1))
	prio_opt.item_selected.connect(func(v: int) -> void:
		ab.priority = v as SoulAbility.Priority
		on_changed.call()
	)
	head.add_child(prio_opt)

	var once_cb := CheckBox.new()
	once_cb.text = "每战一次"
	once_cb.button_pressed = ab.once_per_battle
	once_cb.toggled.connect(func(v: bool) -> void:
		ab.once_per_battle = v
		on_changed.call()
	)
	head.add_child(once_cb)

	var del_btn := Button.new()
	del_btn.text = "删除"
	style_delete_button(del_btn)
	del_btn.pressed.connect(func() -> void:
		if on_assign.is_valid():
			var next: Array[SoulAbility] = abilities.duplicate()
			next.remove_at(index)
			on_assign.call(next)
		else:
			abilities.remove_at(index)
		on_rebuild.call()
		on_changed.call()
	)
	head.add_child(del_btn)

	_build_trigger_section(box, ab, on_rebuild, on_changed)
	build_prereqs_editor(box, ab.prereqs, on_rebuild, on_changed, func(next: Array[BoardPrereq]) -> void: ab.prereqs = next)
	_build_actions_section(box, ab, on_rebuild, on_changed)


static func _build_trigger_section(
	parent: VBoxContainer,
	ab: SoulAbility,
	on_rebuild: Callable,
	on_changed: Callable
) -> void:
	var sec := make_card(Color(0.42, 0.68, 0.92, 0.8), Color(0.115, 0.135, 0.175, 1.0))
	parent.add_child(sec)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	sec.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	top.add_child(make_badge("TRIGGER（多选为 OR）", Color(0.55, 0.80, 1.0)))

	var all_events := SoulAbility.all_event_tags()
	var ev_picker := OptionButton.new()
	for idx in range(all_events.size()):
		ev_picker.add_item(SoulAbility.event_label(all_events[idx]), idx)
	top.add_child(ev_picker)
	var add_ev := Button.new()
	add_ev.text = "+ 添加事件"
	add_ev.pressed.connect(func() -> void:
		var chosen := all_events[ev_picker.selected]
		if not ab.triggers.has(chosen):
			var next_tr: Array[StringName] = ab.triggers.duplicate()
			next_tr.append(chosen)
			ab.triggers = next_tr
			on_rebuild.call()
			on_changed.call()
	)
	top.add_child(add_ev)

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	v.add_child(chips)
	for t_idx in range(ab.triggers.size()):
		var tag := ab.triggers[t_idx]
		var chip := Button.new()
		chip.text = "%s ×" % SoulAbility.event_label(tag)
		chip.pressed.connect(func() -> void:
			var next_tr: Array[StringName] = ab.triggers.duplicate()
			next_tr.remove_at(t_idx)
			ab.triggers = next_tr
			on_rebuild.call()
			on_changed.call()
		)
		chips.add_child(chip)

	var opt_row := HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 10)
	v.add_child(opt_row)

	var range_spin := SpinBox.new()
	range_spin.prefix = "射程:"
	range_spin.custom_minimum_size = Vector2(124, 0)
	range_spin.min_value = 0.0
	range_spin.max_value = 2000.0
	range_spin.step = 2.0
	range_spin.value = ab.max_range
	range_spin.value_changed.connect(func(val: float) -> void:
		ab.max_range = val
		on_changed.call()
	)
	opt_row.add_child(range_spin)

	if ab.triggers.has(GameplayTags.Event_Health_BelowPercent):
		var thr_spin := SpinBox.new()
		thr_spin.prefix = "血量阈值:"
		thr_spin.custom_minimum_size = Vector2(158, 0)
		thr_spin.min_value = 0.01
		thr_spin.max_value = 1.0
		thr_spin.step = 0.05
		thr_spin.value = ab.threshold_ratio
		thr_spin.value_changed.connect(func(val: float) -> void:
			ab.threshold_ratio = val
			on_changed.call()
		)
		opt_row.add_child(thr_spin)

	if ab.triggers.has(GameplayTags.Event_Combat_DamageDealt):
		var crit_cb := CheckBox.new()
		crit_cb.text = "仅暴击"
		crit_cb.button_pressed = ab.require_crit
		crit_cb.toggled.connect(func(val: bool) -> void:
			ab.require_crit = val
			on_changed.call()
		)
		opt_row.add_child(crit_cb)
		var dot_cb := CheckBox.new()
		dot_cb.text = "忽略DoT"
		dot_cb.button_pressed = ab.ignore_dot
		dot_cb.toggled.connect(func(val: bool) -> void:
			ab.ignore_dot = val
			on_changed.call()
		)
		opt_row.add_child(dot_cb)

	if ab.triggers.has(GameplayTags.Event_Combat_SoulUsed):
		build_filter_editor(
			v,
			"来源魂灵过滤 (trigger_filter)",
			ab.trigger_filter,
			func(f: SoulFilter) -> void:
				ab.trigger_filter = f
				on_rebuild.call()
				on_changed.call(),
			on_changed
		)


static func _build_actions_section(
	parent: VBoxContainer,
	ab: SoulAbility,
	on_rebuild: Callable,
	on_changed: Callable
) -> void:
	var sec := make_card(Color(0.36, 0.80, 0.56, 0.8), Color(0.115, 0.135, 0.175, 1.0))
	parent.add_child(sec)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	sec.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	top.add_child(make_badge("ACTIONS（按序执行）", Color(0.48, 0.90, 0.66)))
	var add_act := Button.new()
	add_act.text = "+ 添加动作"
	add_act.pressed.connect(func() -> void:
		var act := SoulAction.new()
		act.verb = SoulAction.Verb.DEAL_DAMAGE
		act.amount_attr = SoulAttrKeys.DAMAGE
		act.unit_target_mode = SoulAction.UnitTargetMode.LOWEST_HP_ENEMY
		var next_acts: Array[SoulAction] = ab.actions.duplicate()
		next_acts.append(act)
		ab.actions = next_acts
		on_rebuild.call()
		on_changed.call()
	)
	top.add_child(add_act)

	for a_idx in range(ab.actions.size()):
		var act := ab.actions[a_idx]
		if act == null:
			continue
		_build_single_action(v, ab, a_idx, act, on_rebuild, on_changed)


static func _build_single_action(
	parent: VBoxContainer,
	ab: SoulAbility,
	a_idx: int,
	act: SoulAction,
	on_rebuild: Callable,
	on_changed: Callable
) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	parent.add_child(box)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	box.add_child(row1)

	var verb_opt := OptionButton.new()
	for idx in range(VERB_LABELS.size()):
		verb_opt.add_item(VERB_LABELS[idx], idx)
	verb_opt.select(clampi(int(act.verb), 0, VERB_LABELS.size() - 1))
	verb_opt.item_selected.connect(func(v: int) -> void:
		act.verb = v as SoulAction.Verb
		on_rebuild.call()
		on_changed.call()
	)
	row1.add_child(verb_opt)

	row1.add_child(_attr_key_option(act.amount_attr, "数值键(留空=固定)", func(k: StringName) -> void:
		act.amount_attr = k
		on_changed.call()
	))

	var flat_spin := SpinBox.new()
	flat_spin.prefix = "固定:"
	flat_spin.custom_minimum_size = Vector2(126, 0)
	flat_spin.min_value = -9999.0
	flat_spin.max_value = 9999.0
	flat_spin.step = 0.5
	flat_spin.value = act.flat_amount
	flat_spin.value_changed.connect(func(v: float) -> void:
		act.flat_amount = v
		on_changed.call()
	)
	row1.add_child(flat_spin)

	var scale_spin := SpinBox.new()
	scale_spin.prefix = "倍率:"
	scale_spin.custom_minimum_size = Vector2(126, 0)
	scale_spin.min_value = 0.0
	scale_spin.max_value = 20.0
	scale_spin.step = 0.1
	scale_spin.value = act.scale
	scale_spin.value_changed.connect(func(v: float) -> void:
		act.scale = v
		on_changed.call()
	)
	row1.add_child(scale_spin)

	var rm := Button.new()
	rm.text = "删"
	style_delete_button(rm)
	rm.pressed.connect(func() -> void:
		var next_acts: Array[SoulAction] = ab.actions.duplicate()
		next_acts.remove_at(a_idx)
		ab.actions = next_acts
		on_rebuild.call()
		on_changed.call()
	)
	row1.add_child(rm)

	var is_soul := (
		act.verb == SoulAction.Verb.HASTE_SOUL
		or act.verb == SoulAction.Verb.SLOW_SOUL
		or act.verb == SoulAction.Verb.FREEZE_SOUL
		or act.verb == SoulAction.Verb.CHARGE_SOUL
		or act.verb == SoulAction.Verb.MODIFY_SOUL_ATTR
	)
	if is_soul:
		_build_soul_action_fields(box, act, on_rebuild, on_changed)
	else:
		_build_unit_action_fields(box, act, on_changed)
	parent.add_child(HSeparator.new())


static func _build_soul_action_fields(
	box: VBoxContainer,
	act: SoulAction,
	on_rebuild: Callable,
	on_changed: Callable
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)

	var cnt_spin := SpinBox.new()
	cnt_spin.prefix = "魂灵数(0=全部):"
	cnt_spin.custom_minimum_size = Vector2(196, 0)
	cnt_spin.min_value = 0
	cnt_spin.max_value = 12
	cnt_spin.value = act.soul_count
	cnt_spin.value_changed.connect(func(v: float) -> void:
		act.soul_count = int(v)
		on_changed.call()
	)
	row.add_child(cnt_spin)

	if act.verb == SoulAction.Verb.MODIFY_SOUL_ATTR:
		row.add_child(_attr_key_option(act.target_attr_key, "目标属性", func(k: StringName) -> void:
			act.target_attr_key = k
			on_changed.call()
		))
		var op_opt := OptionButton.new()
		op_opt.add_item("加值 (ADD)", SoulAction.ModifyOp.ADD)
		op_opt.add_item("倍率 (MUL)", SoulAction.ModifyOp.MUL)
		op_opt.select(clampi(int(act.modify_op), 0, 1))
		op_opt.item_selected.connect(func(v: int) -> void:
			act.modify_op = v as SoulAction.ModifyOp
			on_changed.call()
		)
		row.add_child(op_opt)

	build_filter_editor(
		box,
		"目标魂灵过滤 (soul_filter)",
		act.soul_filter,
		func(f: SoulFilter) -> void:
			act.soul_filter = f
			on_rebuild.call()
			on_changed.call(),
		on_changed
	)


static func _build_unit_action_fields(
	box: VBoxContainer,
	act: SoulAction,
	on_changed: Callable
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)

	var tgt_opt := OptionButton.new()
	for idx in range(UNIT_TARGET_LABELS.size()):
		tgt_opt.add_item(UNIT_TARGET_LABELS[idx], idx)
	tgt_opt.select(clampi(int(act.unit_target_mode), 0, UNIT_TARGET_LABELS.size() - 1))
	tgt_opt.item_selected.connect(func(v: int) -> void:
		act.unit_target_mode = v as SoulAction.UnitTargetMode
		on_changed.call()
	)
	row.add_child(tgt_opt)

	var u_cnt := SpinBox.new()
	u_cnt.prefix = "目标数:"
	u_cnt.custom_minimum_size = Vector2(138, 0)
	u_cnt.min_value = 1
	u_cnt.max_value = 20
	u_cnt.value = act.unit_count
	u_cnt.value_changed.connect(func(v: float) -> void:
		act.unit_count = int(v)
		on_changed.call()
	)
	row.add_child(u_cnt)

	var rng := SpinBox.new()
	rng.prefix = "射程:"
	rng.custom_minimum_size = Vector2(124, 0)
	rng.min_value = 0.0
	rng.max_value = 2000.0
	rng.step = 2.0
	rng.value = act.max_range
	rng.value_changed.connect(func(v: float) -> void:
		act.max_range = v
		on_changed.call()
	)
	row.add_child(rng)

	var proj := SpinBox.new()
	proj.prefix = "弹速:"
	proj.custom_minimum_size = Vector2(124, 0)
	proj.min_value = 0.0
	proj.max_value = 2000.0
	proj.step = 20.0
	proj.value = act.projectile_speed
	proj.value_changed.connect(func(v: float) -> void:
		act.projectile_speed = v
		on_changed.call()
	)
	row.add_child(proj)

	var cue_row := HBoxContainer.new()
	cue_row.add_theme_constant_override("separation", 6)
	box.add_child(cue_row)
	var cue_lbl := Label.new()
	cue_lbl.text = "命中特效:"
	cue_lbl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88))
	cue_row.add_child(cue_lbl)

	var cue_opt := OptionButton.new()
	var cue_opts := BattleCuePresets.hit_cue_options()
	var matched_cue := false
	var sel_cue_idx := 0
	for idx in range(cue_opts.size()):
		var opt: Dictionary = cue_opts[idx]
		var opt_tag := opt["tag"] as StringName
		cue_opt.add_item(String(opt["label"]), idx)
		cue_opt.set_item_metadata(idx, opt_tag)
		if opt_tag == act.hit_cue_tag:
			matched_cue = true
			sel_cue_idx = idx
	if not matched_cue and act.hit_cue_tag != &"":
		var custom_idx := cue_opt.item_count
		cue_opt.add_item("自定义 (%s)" % String(act.hit_cue_tag), custom_idx)
		cue_opt.set_item_metadata(custom_idx, act.hit_cue_tag)
		sel_cue_idx = custom_idx
	cue_opt.select(sel_cue_idx)
	cue_opt.item_selected.connect(func(idx: int) -> void:
		act.hit_cue_tag = cue_opt.get_item_metadata(idx) as StringName
		on_changed.call()
	)
	cue_row.add_child(cue_opt)

	var needs_dur := (
		act.verb == SoulAction.Verb.FREEZE_UNIT
		or act.verb == SoulAction.Verb.APPLY_SWIFT
		or act.verb == SoulAction.Verb.APPLY_SLUGGISH
	)
	if not needs_dur:
		return
	row.add_child(_attr_key_option(act.duration_attr, "时长键", func(k: StringName) -> void:
		act.duration_attr = k
		on_changed.call()
	))
	var dur_spin := SpinBox.new()
	dur_spin.prefix = "固定秒:"
	dur_spin.custom_minimum_size = Vector2(142, 0)
	dur_spin.min_value = 0.0
	dur_spin.max_value = 60.0
	dur_spin.step = 0.1
	dur_spin.value = act.flat_duration
	dur_spin.value_changed.connect(func(v: float) -> void:
		act.flat_duration = v
		on_changed.call()
	)
	row.add_child(dur_spin)


static func build_aura_list_editor(
	parent: VBoxContainer,
	auras: Array[SoulAura],
	on_rebuild: Callable,
	on_changed: Callable,
	is_vessel: bool = false,
	header_text: String = "",
	on_assign: Callable = Callable()
) -> void:
	if not header_text.is_empty():
		var h := Label.new()
		h.text = header_text
		h.add_theme_font_size_override("font_size", 14)
		parent.add_child(h)

	var add_btn := Button.new()
	add_btn.text = "+ 添加容器光环 (SoulAura)" if is_vessel else "+ 添加动态光环 (SoulAura)"
	add_btn.pressed.connect(func() -> void:
		var aura := SoulAura.new()
		aura.target_attr = SoulAttrKeys.DAMAGE
		aura.op = SoulAura.Op.ADD
		aura.value = 10.0
		var empty_pr: Array[BoardPrereq] = []
		aura.prereqs = empty_pr
		if on_assign.is_valid():
			var next: Array[SoulAura] = auras.duplicate()
			next.append(aura)
			on_assign.call(next)
		else:
			auras.append(aura)
		on_rebuild.call()
		on_changed.call()
	)
	parent.add_child(add_btn)

	if auras.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "（当前无光环条目）"
		empty_lbl.modulate = Color(0.65, 0.70, 0.78)
		parent.add_child(empty_lbl)
		return

	for i in range(auras.size()):
		var aura := auras[i]
		if aura == null:
			continue
		_build_aura_card(parent, auras, i, aura, on_rebuild, on_changed, is_vessel, on_assign)


static func _build_aura_card(
	parent: VBoxContainer,
	auras: Array[SoulAura],
	index: int,
	aura: SoulAura,
	on_rebuild: Callable,
	on_changed: Callable,
	is_vessel: bool,
	on_assign: Callable = Callable()
) -> void:
	var card := make_card(Color(0.52, 0.56, 0.96, 1.0))
	parent.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	head.add_child(make_badge("AURA #%d" % (index + 1), Color(0.68, 0.72, 1.0)))

	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "光环名称（可选）"
	name_edit.text = aura.aura_name
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(v: String) -> void:
		aura.aura_name = v
		on_changed.call()
	)
	head.add_child(name_edit)

	var rm := Button.new()
	rm.text = "删除"
	style_delete_button(rm)
	rm.pressed.connect(func() -> void:
		if on_assign.is_valid():
			var next: Array[SoulAura] = auras.duplicate()
			next.remove_at(index)
			on_assign.call(next)
		else:
			auras.remove_at(index)
		on_rebuild.call()
		on_changed.call()
	)
	head.add_child(rm)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)

	row.add_child(_attr_key_option(aura.target_attr, "目标属性", func(k: StringName) -> void:
		aura.target_attr = k
		on_changed.call()
	))

	var op_opt := OptionButton.new()
	for idx in range(AURA_OP_LABELS.size()):
		op_opt.add_item(AURA_OP_LABELS[idx], idx)
	op_opt.select(clampi(int(aura.op), 0, AURA_OP_LABELS.size() - 1))
	op_opt.item_selected.connect(func(v: int) -> void:
		aura.op = v as SoulAura.Op
		on_rebuild.call()
		on_changed.call()
	)
	row.add_child(op_opt)

	var val_spin := SpinBox.new()
	val_spin.prefix = "系数/值:"
	val_spin.custom_minimum_size = Vector2(146, 0)
	val_spin.min_value = -9999.0
	val_spin.max_value = 9999.0
	val_spin.step = 0.05
	val_spin.value = aura.value
	val_spin.value_changed.connect(func(v: float) -> void:
		aura.value = v
		on_changed.call()
	)
	row.add_child(val_spin)

	if aura.op == SoulAura.Op.DERIVED:
		_build_derived_aura_fields(box, aura, on_rebuild, on_changed)

	var scope_hint := "目标魂灵过滤（留空 = 容器内全部魂灵）" if is_vessel else "目标魂灵过滤（留空 = 仅自身）"
	build_filter_editor(
		box,
		scope_hint,
		aura.target_filter,
		func(f: SoulFilter) -> void:
			aura.target_filter = f
			on_rebuild.call()
			on_changed.call(),
		on_changed
	)
	build_prereqs_editor(box, aura.prereqs, on_rebuild, on_changed, func(next: Array[BoardPrereq]) -> void: aura.prereqs = next)




static func _build_derived_aura_fields(
	box: VBoxContainer,
	aura: SoulAura,
	on_rebuild: Callable,
	on_changed: Callable
) -> void:
	var d_row := HBoxContainer.new()
	d_row.add_theme_constant_override("separation", 6)
	box.add_child(d_row)

	var src_opt := OptionButton.new()
	for idx in range(DERIVED_SOURCE_LABELS.size()):
		src_opt.add_item(DERIVED_SOURCE_LABELS[idx], idx)
	src_opt.select(clampi(int(aura.derived_source), 0, DERIVED_SOURCE_LABELS.size() - 1))
	src_opt.item_selected.connect(func(v: int) -> void:
		aura.derived_source = v as SoulAura.DerivedSource
		on_rebuild.call()
		on_changed.call()
	)
	d_row.add_child(src_opt)

	if aura.derived_source != SoulAura.DerivedSource.BOARD_COUNT:
		d_row.add_child(_attr_key_option(aura.source_attr, "源属性键", func(k: StringName) -> void:
			aura.source_attr = k
			on_changed.call()
		))

	var rnd_opt := OptionButton.new()
	for idx in range(ROUND_LABELS.size()):
		rnd_opt.add_item(ROUND_LABELS[idx], idx)
	rnd_opt.select(clampi(int(aura.round_mode), 0, ROUND_LABELS.size() - 1))
	rnd_opt.item_selected.connect(func(v: int) -> void:
		aura.round_mode = v as SoulAura.RoundMode
		on_changed.call()
	)
	d_row.add_child(rnd_opt)

	if aura.derived_source == SoulAura.DerivedSource.BOARD_COUNT:
		build_filter_editor(
			box,
			"计数目标过滤 (count_filter)",
			aura.count_filter,
			func(f: SoulFilter) -> void:
				aura.count_filter = f
				on_rebuild.call()
				on_changed.call(),
			on_changed
		)


static func build_prereqs_editor(
	parent: VBoxContainer,
	prereqs: Array[BoardPrereq],
	on_rebuild: Callable,
	on_changed: Callable,
	on_assign: Callable = Callable()
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	row.add_child(make_badge("PREREQS (%d)" % prereqs.size(), Color(0.78, 0.62, 0.96)))
	var add_p := Button.new()
	add_p.text = "+ 棋盘前置条件"
	add_p.pressed.connect(func() -> void:
		var pr := BoardPrereq.new()
		pr.compare = BoardPrereq.Compare.AT_LEAST
		pr.count = 1
		if on_assign.is_valid():
			var next: Array[BoardPrereq] = prereqs.duplicate()
			next.append(pr)
			on_assign.call(next)
		else:
			prereqs.append(pr)
		on_rebuild.call()
		on_changed.call()
	)
	row.add_child(add_p)

	for p_idx in range(prereqs.size()):
		var pr := prereqs[p_idx]
		if pr == null:
			continue
		var p_card := make_card(Color(0.68, 0.48, 0.92, 0.75), Color(0.11, 0.125, 0.165, 1.0))
		parent.add_child(p_card)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 4)
		p_card.add_child(pv)

		var p_row := HBoxContainer.new()
		p_row.add_theme_constant_override("separation", 6)
		pv.add_child(p_row)
		var cmp_opt := OptionButton.new()
		for c_idx in range(COMPARE_LABELS.size()):
			cmp_opt.add_item(COMPARE_LABELS[c_idx], c_idx)
		cmp_opt.select(clampi(int(pr.compare), 0, COMPARE_LABELS.size() - 1))
		cmp_opt.item_selected.connect(func(v: int) -> void:
			pr.compare = v as BoardPrereq.Compare
			on_changed.call()
		)
		p_row.add_child(cmp_opt)

		var cnt := SpinBox.new()
		cnt.prefix = "数量:"
		cnt.custom_minimum_size = Vector2(124, 0)
		cnt.min_value = 0
		cnt.max_value = 24
		cnt.value = pr.count
		cnt.value_changed.connect(func(v: float) -> void:
			pr.count = int(v)
			on_changed.call()
		)
		p_row.add_child(cnt)

		var neg := CheckBox.new()
		neg.text = "取反"
		neg.button_pressed = pr.negate
		neg.toggled.connect(func(v: bool) -> void:
			pr.negate = v
			on_changed.call()
		)
		p_row.add_child(neg)

		var rm := Button.new()
		rm.text = "删"
		style_delete_button(rm)
		rm.pressed.connect(func() -> void:
			if on_assign.is_valid():
				var next: Array[BoardPrereq] = prereqs.duplicate()
				next.remove_at(p_idx)
				on_assign.call(next)
			else:
				prereqs.remove_at(p_idx)
			on_rebuild.call()
			on_changed.call()
		)
		p_row.add_child(rm)

		build_filter_editor(
			pv,
			"条件过滤",
			pr.filter,
			func(f: SoulFilter) -> void:
				pr.filter = f
				on_rebuild.call()
				on_changed.call(),
			on_changed
		)


static func build_filter_editor(
	parent: VBoxContainer,
	title: String,
	current: SoulFilter,
	on_set_filter: Callable,
	on_changed: Callable
) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	parent.add_child(head)
	head.add_child(make_badge("FILTER · %s" % title, Color(0.42, 0.86, 0.82)))

	if current == null:
		var add_btn := Button.new()
		add_btn.text = "+ 配置过滤"
		add_btn.pressed.connect(func() -> void:
			var flt := SoulFilter.new()
			var empty_sn: Array[StringName] = []
			flt.required_types = empty_sn.duplicate()
			flt.any_types = empty_sn.duplicate()
			flt.required_tags = empty_sn.duplicate()
			flt.excluded_tags = empty_sn.duplicate()
			var empty_ch: Array[SoulFilter] = []
			flt.children = empty_ch
			on_set_filter.call(flt)
		)
		head.add_child(add_btn)
		return

	var clear_btn := Button.new()
	clear_btn.text = "清除"
	clear_btn.pressed.connect(func() -> void:
		on_set_filter.call(null)
	)
	head.add_child(clear_btn)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var pos_opt := OptionButton.new()
	for idx in range(POSITION_LABELS.size()):
		pos_opt.add_item(POSITION_LABELS[idx], idx)
	pos_opt.select(clampi(int(current.position_scope), 0, POSITION_LABELS.size() - 1))
	pos_opt.item_selected.connect(func(v: int) -> void:
		current.position_scope = v as SoulFilter.PositionScope
		on_changed.call()
	)
	row.add_child(pos_opt)

	var active_cb := CheckBox.new()
	active_cb.text = "仅主动冷却"
	active_cb.button_pressed = current.require_active_cooldown
	active_cb.toggled.connect(func(v: bool) -> void:
		current.require_active_cooldown = v
		on_changed.call()
	)
	row.add_child(active_cb)

	var neg_cb := CheckBox.new()
	neg_cb.text = "取反"
	neg_cb.button_pressed = current.negate
	neg_cb.toggled.connect(func(v: bool) -> void:
		current.negate = v
		on_changed.call()
	)
	row.add_child(neg_cb)

	var types_flow := HFlowContainer.new()
	types_flow.add_theme_constant_override("h_separation", 6)
	parent.add_child(types_flow)
	for stype in SOUL_TYPES:
		var cb := CheckBox.new()
		cb.text = SoulText.type_name(stype)
		cb.button_pressed = current.required_types.has(stype)
		cb.toggled.connect(func(on: bool) -> void:
			var next_types: Array[StringName] = current.required_types.duplicate()
			if on and not next_types.has(stype):
				next_types.append(stype)
			elif not on:
				next_types.erase(stype)
			current.required_types = next_types
			on_changed.call()
		)
		types_flow.add_child(cb)


static func _attr_key_option(
	current_key: StringName,
	empty_label: String,
	on_selected: Callable
) -> OptionButton:
	var opt := OptionButton.new()
	opt.add_item(empty_label, 0)
	var sel := 0
	for idx in range(SoulAttrKeys.ALL_KEYS.size()):
		var k := SoulAttrKeys.ALL_KEYS[idx]
		opt.add_item("%s (%s)" % [SoulAttrKeys.display_name(k), String(k)], idx + 1)
		if k == current_key:
			sel = idx + 1
	opt.select(sel)
	opt.item_selected.connect(func(v: int) -> void:
		if v <= 0:
			on_selected.call(&"")
		else:
			on_selected.call(SoulAttrKeys.ALL_KEYS[v - 1])
	)
	return opt


static func style_delete_button(btn: Button) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_color_override("font_color", Color(0.95, 0.36, 0.36, 1.0))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.55, 0.55, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.82, 0.24, 0.24, 1.0))
