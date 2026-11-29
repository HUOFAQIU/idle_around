@tool
extends RefCounted

const IO_SCRIPT = preload("res://engine_tools/soul_studio/soul_studio_io.gd")

const TARGET_MODES: Array[String] = ["RANDOM", "ALL", "LOWEST_HP_PERCENT", "NEAREST", "REPEAT"]
const SOUL_TARGET_MODES: Array[String] = ["LEFT", "RIGHT", "BOTH_SIDES", "RANDOM", "ALL"]
const PLACEHOLDERS: Array[String] = [
	"{cooldown}",
	"{damage}",
	"{damage_per_soul}",
	"{cast_times}",
	"{shield}",
	"{heal}",
	"{poison}",
	"{burn}",
	"{regen}",
	"{haste}",
	"{slow}",
	"{freeze}",
	"{charge}",
]


static func populate_basic_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return

	_add_section_title(container, "基础信息")
	var info_grid := GridContainer.new()
	info_grid.columns = 2
	info_grid.add_theme_constant_override("h_separation", 10)
	info_grid.add_theme_constant_override("v_separation", 6)
	container.add_child(info_grid)

	_add_label(info_grid, "资源 ID")
	var id_lbl := Label.new()
	id_lbl.text = "%s  (%s)" % [String(entry.get("id", "")), String(entry.get("path", ""))]
	id_lbl.modulate = Color(0.72, 0.78, 0.88)
	info_grid.add_child(id_lbl)

	_add_label(info_grid, "中文名")
	var name_edit := LineEdit.new()
	name_edit.text = soul.item_name
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(v: String) -> void:
		soul.item_name = v
		on_changed.call()
	)
	info_grid.add_child(name_edit)

	_add_label(info_grid, "尺寸占格")
	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 6)
	var cur_size: StringName = IO_SCRIPT.get_size_tag(soul)
	for size_tag in [&"Soul.tags.Small", &"Soul.tags.Medium", &"Soul.tags.Large"]:
		var btn := Button.new()
		btn.toggle_mode = true
		btn.button_pressed = cur_size == size_tag
		var grid: Vector2i = IO_SCRIPT.SIZE_TO_GRID[size_tag]
		btn.text = "%s (%dx%d)" % [SoulText.size_name(size_tag), grid.x, grid.y]
		btn.pressed.connect(func() -> void:
			IO_SCRIPT.set_size_tag(soul, size_tag)
			populate_basic_tab(container, entry, on_changed)
			on_changed.call()
		)
		size_row.add_child(btn)
	info_grid.add_child(size_row)

	_add_section_title(container, "类型词条（Soul.types.*）")
	var types_flow := HFlowContainer.new()
	types_flow.add_theme_constant_override("h_separation", 8)
	types_flow.add_theme_constant_override("v_separation", 4)
	container.add_child(types_flow)
	var all_types: Array[StringName] = []
	all_types.append_array(IO_SCRIPT.KNOWN_TYPES)
	for t in soul.types:
		if not all_types.has(t):
			all_types.append(t)
	for type_tag in all_types:
		var cb := CheckBox.new()
		cb.text = "%s (%s)" % [SoulText.type_name(type_tag), String(type_tag).get_slice(".", 2)]
		cb.button_pressed = soul.types.has(type_tag)
		cb.toggled.connect(func(on: bool) -> void:
			if on and not soul.types.has(type_tag):
				soul.types.append(type_tag)
			elif not on:
				soul.types.erase(type_tag)
			on_changed.call()
		)
		types_flow.add_child(cb)

	_add_section_title(container, "效果标签（Soul.tags.*）")
	var tags_flow := HFlowContainer.new()
	tags_flow.add_theme_constant_override("h_separation", 8)
	tags_flow.add_theme_constant_override("v_separation", 4)
	container.add_child(tags_flow)
	for eff_tag in IO_SCRIPT.KNOWN_EFFECT_TAGS:
		var cb := CheckBox.new()
		cb.text = String(eff_tag).get_slice(".", 2)
		cb.button_pressed = soul.tags.has(eff_tag)
		cb.toggled.connect(func(on: bool) -> void:
			if on and not soul.tags.has(eff_tag):
				soul.tags.append(eff_tag)
			elif not on:
				soul.tags.erase(eff_tag)
			on_changed.call()
		)
		tags_flow.add_child(cb)

	if soul.skill == null:
		_add_section_title(container, "被动魂灵（无主动 SkillDefinition）")
		return

	_add_section_title(container, "主动技能基础参数")
	var skill := soul.skill
	var skill_grid := GridContainer.new()
	skill_grid.columns = 4
	skill_grid.add_theme_constant_override("h_separation", 10)
	skill_grid.add_theme_constant_override("v_separation", 6)
	container.add_child(skill_grid)

	_add_spin_pair(skill_grid, "冷却 (秒)", skill.cooldown_seconds, 0.0, 60.0, 0.1, func(v: float) -> void:
		skill.cooldown_seconds = v
		on_changed.call()
	)
	_add_spin_pair(skill_grid, "多重触发", float(skill.cast_times), 1.0, 12.0, 1.0, func(v: float) -> void:
		skill.cast_times = int(v)
		on_changed.call()
	)
	_add_spin_pair(skill_grid, "吟唱 (秒)", skill.cast_time, 0.0, 10.0, 0.1, func(v: float) -> void:
		skill.cast_time = v
		on_changed.call()
	)
	_add_spin_pair(skill_grid, "暴击率", skill.crit_chance, 0.0, 1.0, 0.01, func(v: float) -> void:
		skill.crit_chance = v
		on_changed.call()
	)
	_add_spin_pair(skill_grid, "暴击倍率", skill.crit_multiplier, 1.0, 5.0, 0.1, func(v: float) -> void:
		skill.crit_multiplier = v
		on_changed.call()
	)


static func populate_steps_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null or soul.skill == null:
		_add_label(container, "当前魂灵没有挂载 SkillDefinition。")
		return
	var skill := soul.skill
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 8)
	container.add_child(toolbar)

	var add_dmg := Button.new()
	add_dmg.text = "+ 添加直伤步骤"
	add_dmg.pressed.connect(func() -> void:
		_append_damage_step(skill)
		populate_steps_tab(container, entry, on_changed)
		on_changed.call()
	)
	toolbar.add_child(add_dmg)

	var add_soul := Button.new()
	add_soul.text = "+ 添加魂灵加速/减速步骤"
	add_soul.pressed.connect(func() -> void:
		_append_soul_step(skill)
		populate_steps_tab(container, entry, on_changed)
		on_changed.call()
	)
	toolbar.add_child(add_soul)

	for i in range(skill.steps.size()):
		var step := skill.steps[i]
		var card := PanelContainer.new()
		container.add_child(card)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		card.add_child(box)

		var head := HBoxContainer.new()
		box.add_child(head)
		var title := Label.new()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text = "Step %d · %s" % [i + 1, "单位步骤 (UnitSkillStep)" if step is UnitSkillStep else "魂灵步骤 (SoulSkillStep)"]
		head.add_child(title)
		var del_btn := Button.new()
		del_btn.text = "删除"
		del_btn.pressed.connect(func() -> void:
			skill.steps.remove_at(i)
			populate_steps_tab(container, entry, on_changed)
			on_changed.call()
		)
		head.add_child(del_btn)

		if step is UnitSkillStep:
			_build_unit_step_fields(box, step as UnitSkillStep, on_changed)
		elif step is SoulSkillStep:
			_build_soul_step_fields(box, step as SoulSkillStep, on_changed)


static func populate_triggers_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return
	var add_btn := Button.new()
	add_btn.text = "+ 添加触发器 (PassiveTrigger)"
	add_btn.pressed.connect(func() -> void:
		var trig := PassiveTrigger.new()
		trig.event_tag = &"Event.Combat.SoulUsed"
		trig.charge_source_seconds = 0.5
		soul.triggers.append(trig)
		populate_triggers_tab(container, entry, on_changed)
		on_changed.call()
	)
	container.add_child(add_btn)

	for i in range(soul.triggers.size()):
		var trig := soul.triggers[i]
		if trig == null:
			continue
		var card := PanelContainer.new()
		container.add_child(card)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		card.add_child(box)

		var head := HBoxContainer.new()
		box.add_child(head)
		var title := Label.new()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text = "触发器 %d · %s" % [i + 1, PassiveTrigger.event_label(trig.event_tag)]
		head.add_child(title)
		var del_btn := Button.new()
		del_btn.text = "删除"
		del_btn.pressed.connect(func() -> void:
			soul.triggers.remove_at(i)
			populate_triggers_tab(container, entry, on_changed)
			on_changed.call()
		)
		head.add_child(del_btn)

		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 4)
		box.add_child(grid)

		_add_label(grid, "事件")
		var ev_opt := OptionButton.new()
		var sel := 0
		var all_events := PassiveTrigger.all_event_tags()
		for idx in range(all_events.size()):
			ev_opt.add_item(PassiveTrigger.event_label(all_events[idx]), idx)
			if all_events[idx] == trig.event_tag:
				sel = idx
		ev_opt.select(sel)
		ev_opt.item_selected.connect(func(idx: int) -> void:
			trig.event_tag = all_events[idx]
			on_changed.call()
		)
		grid.add_child(ev_opt)

		_add_spin_pair(grid, "射程限制", trig.max_range, 0.0, 2000.0, 2.0, func(v: float) -> void:
			trig.max_range = v
			on_changed.call()
		)
		_add_spin_pair(grid, "自身充能 (秒)", trig.charge_source_seconds, 0.0, 30.0, 0.1, func(v: float) -> void:
			trig.charge_source_seconds = v
			on_changed.call()
		)
		_add_spin_pair(grid, "数值幅度", trig.magnitude, 0.0, 999.0, 1.0, func(v: float) -> void:
			trig.magnitude = v
			on_changed.call()
		)
		_add_spin_pair(grid, "血量阈值", trig.threshold_ratio, 0.0, 1.0, 0.05, func(v: float) -> void:
			trig.threshold_ratio = v
			on_changed.call()
		)
		var adj_cb := CheckBox.new()
		adj_cb.text = "仅相邻魂灵"
		adj_cb.button_pressed = trig.require_adjacent
		adj_cb.toggled.connect(func(on: bool) -> void:
			trig.require_adjacent = on
			on_changed.call()
		)
		grid.add_child(adj_cb)
		var once_cb := CheckBox.new()
		once_cb.text = "单场仅一次"
		once_cb.button_pressed = trig.once_per_battle
		once_cb.toggled.connect(func(on: bool) -> void:
			trig.once_per_battle = on
			on_changed.call()
		)
		grid.add_child(once_cb)
		var crit_cb := CheckBox.new()
		crit_cb.text = "仅暴击触发"
		crit_cb.button_pressed = trig.require_crit
		crit_cb.toggled.connect(func(on: bool) -> void:
			trig.require_crit = on
			on_changed.call()
		)
		grid.add_child(crit_cb)
		var dot_cb := CheckBox.new()
		dot_cb.text = "忽略DoT跳伤"
		dot_cb.button_pressed = trig.ignore_dot
		dot_cb.toggled.connect(func(on: bool) -> void:
			trig.ignore_dot = on
			on_changed.call()
		)
		grid.add_child(dot_cb)


static func populate_emotions_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	container.add_child(add_row)
	var emo_opt := OptionButton.new()
	for idx in range(SoulEmotion.IDS.size()):
		var eid := SoulEmotion.IDS[idx]
		emo_opt.add_item("%s (%s)" % [SoulEmotion.display_name(eid), String(eid)], idx)
	add_row.add_child(emo_opt)
	var add_btn := Button.new()
	add_btn.text = "+ 添加情绪区间"
	add_btn.pressed.connect(func() -> void:
		var chosen := SoulEmotion.IDS[emo_opt.selected]
		if not soul.emotion_ranges.has(chosen):
			soul.emotion_ranges[chosen] = Vector2(5.0, 2.0) if chosen == &"cooldown" else Vector2(10.0, 40.0)
			populate_emotions_tab(container, entry, on_changed)
			on_changed.call()
	)
	add_row.add_child(add_btn)

	for emo_id in SoulEmotion.ordered_ids(soul.emotion_ranges):
		var raw: Variant = SoulEmotion.dict_get(soul.emotion_ranges, emo_id, Vector2.ZERO)
		if not (raw is Vector2):
			continue
		var vec := raw as Vector2
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		container.add_child(row)

		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(130, 0)
		lbl.text = "%s (%s)" % [SoulEmotion.display_name(emo_id), String(emo_id)]
		row.add_child(lbl)

		var min_spin := SpinBox.new()
		min_spin.min_value = 0.0
		min_spin.max_value = 9999.0
		min_spin.step = 0.1 if emo_id == &"cooldown" else 1.0
		min_spin.value = vec.x
		min_spin.prefix = "0%:"
		min_spin.value_changed.connect(func(v: float) -> void:
			var cur: Vector2 = soul.emotion_ranges.get(emo_id, vec)
			soul.emotion_ranges[emo_id] = Vector2(v, cur.y)
			on_changed.call()
		)
		row.add_child(min_spin)

		var max_spin := SpinBox.new()
		max_spin.min_value = 0.0
		max_spin.max_value = 9999.0
		max_spin.step = 0.1 if emo_id == &"cooldown" else 1.0
		max_spin.value = vec.y
		max_spin.prefix = "100%:"
		max_spin.value_changed.connect(func(v: float) -> void:
			var cur: Vector2 = soul.emotion_ranges.get(emo_id, vec)
			soul.emotion_ranges[emo_id] = Vector2(cur.x, v)
			on_changed.call()
		)
		row.add_child(max_spin)

		var rm := Button.new()
		rm.text = "移除"
		rm.pressed.connect(func() -> void:
			soul.emotion_ranges.erase(emo_id)
			soul.emotion_ranges.erase(String(emo_id))
			populate_emotions_tab(container, entry, on_changed)
			on_changed.call()
		)
		row.add_child(rm)


static func populate_tooltip_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return

	var ph_flow := HFlowContainer.new()
	ph_flow.add_theme_constant_override("h_separation", 4)
	ph_flow.add_theme_constant_override("v_separation", 4)
	container.add_child(ph_flow)

	var edit := TextEdit.new()
	edit.custom_minimum_size = Vector2(0, 260)
	edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit.text = "\n---\n".join(soul.tooltip_blocks)
	edit.text_changed.connect(func() -> void:
		var parts := edit.text.split("\n---\n")
		var next: Array[String] = []
		for p in parts:
			next.append(p)
		soul.tooltip_blocks = next
		on_changed.call()
	)
	container.add_child(edit)

	for ph in PLACEHOLDERS:
		var btn := Button.new()
		btn.text = ph
		btn.pressed.connect(func() -> void:
			edit.insert_text_at_caret(ph)
		)
		ph_flow.add_child(btn)


static func _build_unit_step_fields(box: VBoxContainer, step: UnitSkillStep, on_changed: Callable) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)

	if step.target_rule != null:
		var rule := step.target_rule
		_add_label(grid, "目标规则")
		var opt := OptionButton.new()
		for idx in range(TARGET_MODES.size()):
			opt.add_item(TARGET_MODES[idx], idx)
		opt.select(clampi(rule.mode, 0, TARGET_MODES.size() - 1))
		opt.item_selected.connect(func(idx: int) -> void:
			rule.mode = idx as TargetRule.Mode
			on_changed.call()
		)
		grid.add_child(opt)

		_add_spin_pair(grid, "目标数", float(rule.count), 1.0, 20.0, 1.0, func(v: float) -> void:
			rule.count = int(v)
			on_changed.call()
		)
		_add_spin_pair(grid, "最大射程", rule.max_range, 0.0, 2000.0, 2.0, func(v: float) -> void:
			rule.max_range = v
			on_changed.call()
		)

	_add_spin_pair(grid, "状态层数", step.status_magnitude, 0.0, 999.0, 1.0, func(v: float) -> void:
		step.status_magnitude = v
		on_changed.call()
	)
	_add_spin_pair(grid, "效果时长", step.effect_duration, 0.0, 60.0, 0.1, func(v: float) -> void:
		step.effect_duration = v
		on_changed.call()
	)

	for eff in step.effects:
		if eff == null:
			continue
		for exec in eff.executions:
			if exec is SoulDamageExecution:
				var dmg_exec := exec as SoulDamageExecution
				_add_spin_pair(grid, "基础伤害", dmg_exec.base_damage, 0.0, 9999.0, 1.0, func(v: float) -> void:
					dmg_exec.base_damage = v
					on_changed.call()
				)
				_add_spin_pair(grid, "同族增伤", dmg_exec.bonus_per_matching_soul, 0.0, 999.0, 1.0, func(v: float) -> void:
					dmg_exec.bonus_per_matching_soul = v
					on_changed.call()
				)
			elif exec is PoisonDamageExecution:
				var poison_exec := exec as PoisonDamageExecution
				_add_spin_pair(grid, "剧毒直伤", poison_exec.base_damage, 0.0, 9999.0, 1.0, func(v: float) -> void:
					poison_exec.base_damage = v
					on_changed.call()
				)
			elif exec is ShieldExecution:
				var sh_exec := exec as ShieldExecution
				_add_spin_pair(grid, "基础护盾", sh_exec.base_shield, 0.0, 9999.0, 1.0, func(v: float) -> void:
					sh_exec.base_shield = v
					on_changed.call()
				)
			elif exec is HealExecution:
				var hl_exec := exec as HealExecution
				_add_spin_pair(grid, "基础治疗", hl_exec.base_heal, 0.0, 9999.0, 1.0, func(v: float) -> void:
					hl_exec.base_heal = v
					on_changed.call()
				)


static func _build_soul_step_fields(box: VBoxContainer, step: SoulSkillStep, on_changed: Callable) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)

	if step.target_rule != null:
		var rule := step.target_rule
		_add_label(grid, "魂灵位置")
		var opt := OptionButton.new()
		for idx in range(SOUL_TARGET_MODES.size()):
			opt.add_item(SOUL_TARGET_MODES[idx], idx)
		opt.select(clampi(rule.mode, 0, SOUL_TARGET_MODES.size() - 1))
		opt.item_selected.connect(func(idx: int) -> void:
			rule.mode = idx as SoulTargetRule.Mode
			on_changed.call()
		)
		grid.add_child(opt)
		_add_spin_pair(grid, "数量", float(rule.count), 1.0, 12.0, 1.0, func(v: float) -> void:
			rule.count = int(v)
			on_changed.call()
		)

	_add_spin_pair(grid, "加速 (秒)", step.haste_duration, 0.0, 60.0, 0.1, func(v: float) -> void:
		step.haste_duration = v
		on_changed.call()
	)
	_add_spin_pair(grid, "减速 (秒)", step.slow_duration, 0.0, 60.0, 0.1, func(v: float) -> void:
		step.slow_duration = v
		on_changed.call()
	)
	_add_spin_pair(grid, "冻结 (秒)", step.freeze_duration, 0.0, 60.0, 0.1, func(v: float) -> void:
		step.freeze_duration = v
		on_changed.call()
	)
	_add_spin_pair(grid, "充能 (秒)", step.charge_duration, 0.0, 60.0, 0.1, func(v: float) -> void:
		step.charge_duration = v
		on_changed.call()
	)


static func _append_damage_step(skill: SkillDefinition) -> void:
	var query := GameplayTagQuery.new()
	query.ignore_tags = Array([&"State.Dead"], TYPE_STRING_NAME, &"", null)
	var exec := SoulDamageExecution.new()
	exec.base_damage = 25.0
	var effect := GameplayEffect.new()
	effect.application_query = query
	var execs: Array[GameplayExecutionCalculation] = [exec]
	effect.executions = execs
	var rule := TargetRule.new()
	rule.mode = TargetRule.Mode.LOWEST_HP_PERCENT
	rule.max_range = 32.0
	var step := UnitSkillStep.new()
	step.target_rule = rule
	var effects: Array[GameplayEffect] = [effect]
	step.effects = effects
	skill.steps.append(step)


static func _append_soul_step(skill: SkillDefinition) -> void:
	var rule := SoulTargetRule.new()
	rule.mode = SoulTargetRule.Mode.BOTH_SIDES
	var step := SoulSkillStep.new()
	step.target_rule = rule
	step.haste_duration = 2.0
	skill.steps.append(step)


static func _add_section_title(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.modulate = Color(0.86, 0.92, 1.0)
	parent.add_child(lbl)


static func _add_label(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	parent.add_child(lbl)


static func _add_spin_pair(
	parent: Control,
	label_text: String,
	value: float,
	min_v: float,
	max_v: float,
	step_v: float,
	on_change: Callable
) -> void:
	_add_label(parent, label_text)
	var spin := SpinBox.new()
	spin.min_value = min_v
	spin.max_value = max_v
	spin.step = step_v
	spin.value = value
	spin.value_changed.connect(on_change)
	parent.add_child(spin)


static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
