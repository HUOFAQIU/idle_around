@tool
extends RefCounted

const IO_SCRIPT := preload("res://engine_tools/soul_studio/soul_studio_io.gd")

const EFFECT_TAGS: Array[StringName] = [
	&"Soul.tags.Damage",
	&"Soul.tags.DamageReference",
	&"Soul.tags.Burn",
	&"Soul.tags.Poison",
	&"Soul.tags.Shield",
	&"Soul.tags.Heal",
	&"Soul.tags.Regen",
	&"Soul.tags.Haste",
	&"Soul.tags.Slow",
	&"Soul.tags.Freeze",
	&"Soul.tags.Charge",
]

const SOUL_TYPES: Array[StringName] = [
	&"Soul.types.Wolf",
	&"Soul.types.Animal",
	&"Soul.types.Weapon",
	&"Soul.types.Tool",
	&"Soul.types.Slime",
]

const VERB_LABELS: Array[String] = [
	"造成伤害", "施加灼烧", "施加剧毒", "获得护盾", "治疗",
	"施加再生", "冻结单位", "施加迅捷", "施加迟缓",
	"魂灵加速", "魂灵减速", "魂灵冻结", "魂灵充能", "修改魂灵属性", "自定义效果",
]


static func populate_basic_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return

	_add_section_title(container, "基础身份")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	container.add_child(grid)

	_add_label(grid, "中文名")
	var name_edit := LineEdit.new()
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text = soul.item_name
	name_edit.text_changed.connect(func(v: String) -> void:
		soul.item_name = v
		on_changed.call()
	)
	grid.add_child(name_edit)

	_add_label(grid, "尺寸（联动占格与标签）")
	var size_opt := OptionButton.new()
	var size_keys: Array[StringName] = [&"Soul.tags.Small", &"Soul.tags.Medium", &"Soul.tags.Large"]
	var size_labels: Array[String] = ["小型 (1×2)", "中型 (2×2)", "大型 (3×2)"]
	var cur_size := IO_SCRIPT.get_size_tag(soul)
	var sel_idx := 0
	for i in range(size_keys.size()):
		size_opt.add_item(size_labels[i], i)
		if size_keys[i] == cur_size:
			sel_idx = i
	size_opt.select(sel_idx)
	size_opt.item_selected.connect(func(idx: int) -> void:
		IO_SCRIPT.set_size_tag(soul, size_keys[idx])
		on_changed.call()
	)
	grid.add_child(size_opt)

	_add_section_title(container, "语义类型（Soul.types.*）")
	var types_flow := HFlowContainer.new()
	types_flow.add_theme_constant_override("h_separation", 8)
	container.add_child(types_flow)
	for stype in SOUL_TYPES:
		var cb := CheckBox.new()
		cb.text = SoulText.type_name(stype)
		cb.button_pressed = soul.types.has(stype)
		cb.toggled.connect(func(on: bool) -> void:
			if on and not soul.types.has(stype):
				soul.types.append(stype)
			elif not on:
				soul.types.erase(stype)
			on_changed.call()
		)
		types_flow.add_child(cb)

	_add_section_title(container, "效果标签（Soul.tags.*）")
	var tags_flow := HFlowContainer.new()
	tags_flow.add_theme_constant_override("h_separation", 8)
	container.add_child(tags_flow)
	for eff_tag in EFFECT_TAGS:
		var cb := CheckBox.new()
		cb.text = String(eff_tag).trim_prefix("Soul.tags.")
		cb.button_pressed = soul.tags.has(eff_tag)
		cb.toggled.connect(func(on: bool) -> void:
			if on and not soul.tags.has(eff_tag):
				soul.tags.append(eff_tag)
			elif not on:
				soul.tags.erase(eff_tag)
			on_changed.call()
		)
		tags_flow.add_child(cb)

	_add_section_title(container, "基础属性表（base_attributes）")
	var attr_bar := HBoxContainer.new()
	attr_bar.add_theme_constant_override("separation", 8)
	container.add_child(attr_bar)
	var attr_picker := OptionButton.new()
	for i in range(SoulAttrKeys.ALL_KEYS.size()):
		var k := SoulAttrKeys.ALL_KEYS[i]
		attr_picker.add_item("%s (%s)" % [SoulAttrKeys.display_name(k), String(k)], i)
	attr_bar.add_child(attr_picker)
	var add_attr_btn := Button.new()
	add_attr_btn.text = "+ 添加属性"
	add_attr_btn.pressed.connect(func() -> void:
		var k := SoulAttrKeys.ALL_KEYS[attr_picker.selected]
		if not soul.base_attributes.has(k):
			soul.base_attributes[k] = 0.0
		populate_basic_tab(container, entry, on_changed)
		on_changed.call()
	)
	attr_bar.add_child(add_attr_btn)

	for raw_k in soul.base_attributes.keys():
		var attr_k := StringName(String(raw_k))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		container.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s (%s)" % [SoulAttrKeys.display_name(attr_k), String(attr_k)]
		lbl.custom_minimum_size = Vector2(180, 0)
		row.add_child(lbl)
		var spin := SpinBox.new()
		spin.min_value = -9999.0
		spin.max_value = 9999.0
		spin.step = 0.1
		spin.value = float(soul.base_attributes[raw_k])
		spin.value_changed.connect(func(v: float) -> void:
			soul.base_attributes[raw_k] = v
			on_changed.call()
		)
		row.add_child(spin)
		var rm := Button.new()
		rm.text = "删"
		rm.pressed.connect(func() -> void:
			soul.base_attributes.erase(raw_k)
			populate_basic_tab(container, entry, on_changed)
			on_changed.call()
		)
		row.add_child(rm)


static func populate_steps_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return

	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 8)
	container.add_child(toolbar)

	var add_active := Button.new()
	add_active.text = "+ 添加主动 Ability"
	add_active.pressed.connect(func() -> void:
		var act := SoulAction.new()
		act.verb = SoulAction.Verb.DEAL_DAMAGE
		act.amount_attr = SoulAttrKeys.DAMAGE
		act.unit_target_mode = SoulAction.UnitTargetMode.LOWEST_HP_ENEMY
		var ab := SoulAbility.new()
		ab.ability_name = "新主动能力"
		var trigs: Array[StringName] = [SoulAbility.TRIGGER_ON_USE]
		ab.triggers = trigs
		var acts: Array[SoulAction] = [act]
		ab.actions = acts
		soul.abilities.append(ab)
		populate_steps_tab(container, entry, on_changed)
		on_changed.call()
	)
	toolbar.add_child(add_active)

	var add_passive := Button.new()
	add_passive.text = "+ 添加触发 Ability"
	add_passive.pressed.connect(func() -> void:
		var act := SoulAction.new()
		act.verb = SoulAction.Verb.CHARGE_SOUL
		act.flat_amount = 0.5
		var ab := SoulAbility.new()
		ab.ability_name = "新触发能力"
		var trigs: Array[StringName] = [GameplayTags.Event_Combat_SoulUsed]
		ab.triggers = trigs
		var acts: Array[SoulAction] = [act]
		ab.actions = acts
		soul.abilities.append(ab)
		populate_steps_tab(container, entry, on_changed)
		on_changed.call()
	)
	toolbar.add_child(add_passive)

	for i in range(soul.abilities.size()):
		var ab := soul.abilities[i]
		if ab == null:
			continue
		var card := PanelContainer.new()
		container.add_child(card)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		card.add_child(box)

		var head := HBoxContainer.new()
		box.add_child(head)
		var trig_names: PackedStringArray = []
		for tag in ab.triggers:
			trig_names.append(SoulAbility.event_label(tag))
		var title := Label.new()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.text = "Ability %d · [%s]" % [i + 1, " / ".join(trig_names)]
		head.add_child(title)
		var del_btn := Button.new()
		del_btn.text = "删除"
		del_btn.pressed.connect(func() -> void:
			soul.abilities.remove_at(i)
			populate_steps_tab(container, entry, on_changed)
			on_changed.call()
		)
		head.add_child(del_btn)

		for a_idx in range(ab.actions.size()):
			var act := ab.actions[a_idx]
			if act == null:
				continue
			var arow := HBoxContainer.new()
			arow.add_theme_constant_override("separation", 6)
			box.add_child(arow)
			var verb_opt := OptionButton.new()
			for v_idx in range(VERB_LABELS.size()):
				verb_opt.add_item(VERB_LABELS[v_idx], v_idx)
			verb_opt.select(clampi(int(act.verb), 0, VERB_LABELS.size() - 1))
			verb_opt.item_selected.connect(func(v: int) -> void:
				act.verb = v as SoulAction.Verb
				on_changed.call()
			)
			arow.add_child(verb_opt)
			var attr_edit := LineEdit.new()
			attr_edit.placeholder_text = "amount_attr"
			attr_edit.text = String(act.amount_attr)
			attr_edit.custom_minimum_size = Vector2(110, 0)
			attr_edit.text_changed.connect(func(s: String) -> void:
				act.amount_attr = StringName(s.strip_edges())
				on_changed.call()
			)
			arow.add_child(attr_edit)
			var range_spin := SpinBox.new()
			range_spin.prefix = "射程:"
			range_spin.min_value = 0.0
			range_spin.max_value = 2000.0
			range_spin.value = act.max_range
			range_spin.value_changed.connect(func(v: float) -> void:
				act.max_range = v
				on_changed.call()
			)
			arow.add_child(range_spin)


static func populate_triggers_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return

	var add_btn := Button.new()
	add_btn.text = "+ 添加动态光环 (SoulAura)"
	add_btn.pressed.connect(func() -> void:
		var aura := SoulAura.new()
		aura.target_attr = SoulAttrKeys.DAMAGE
		aura.op = SoulAura.Op.ADD
		aura.value = 10.0
		soul.auras.append(aura)
		populate_triggers_tab(container, entry, on_changed)
		on_changed.call()
	)
	container.add_child(add_btn)

	for i in range(soul.auras.size()):
		var aura := soul.auras[i]
		if aura == null:
			continue
		var card := PanelContainer.new()
		container.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var attr_opt := OptionButton.new()
		var sel := 0
		for idx in range(SoulAttrKeys.ALL_KEYS.size()):
			var k := SoulAttrKeys.ALL_KEYS[idx]
			attr_opt.add_item(SoulAttrKeys.display_name(k), idx)
			if k == aura.target_attr:
				sel = idx
		attr_opt.select(sel)
		attr_opt.item_selected.connect(func(idx: int) -> void:
			aura.target_attr = SoulAttrKeys.ALL_KEYS[idx]
			on_changed.call()
		)
		row.add_child(attr_opt)

		var op_opt := OptionButton.new()
		op_opt.add_item("ADD", SoulAura.Op.ADD)
		op_opt.add_item("MUL", SoulAura.Op.MUL)
		op_opt.add_item("DERIVED", SoulAura.Op.DERIVED)
		op_opt.select(clampi(int(aura.op), 0, 2))
		op_opt.item_selected.connect(func(idx: int) -> void:
			aura.op = idx as SoulAura.Op
			on_changed.call()
		)
		row.add_child(op_opt)

		var val_spin := SpinBox.new()
		val_spin.min_value = -9999.0
		val_spin.max_value = 9999.0
		val_spin.step = 0.1
		val_spin.value = aura.value
		val_spin.value_changed.connect(func(v: float) -> void:
			aura.value = v
			on_changed.call()
		)
		row.add_child(val_spin)

		var rm := Button.new()
		rm.text = "删除"
		rm.pressed.connect(func() -> void:
			soul.auras.remove_at(i)
			populate_triggers_tab(container, entry, on_changed)
			on_changed.call()
		)
		row.add_child(rm)


static func populate_emotions_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return
	_add_section_title(container, "情绪区间（emotion_ranges）")

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	container.add_child(add_row)
	var picker := OptionButton.new()
	for i in range(SoulEmotion.IDS.size()):
		var eid := SoulEmotion.IDS[i]
		picker.add_item("%s (%s)" % [SoulEmotion.display_name(eid), String(eid)], i)
	add_row.add_child(picker)
	var add_btn := Button.new()
	add_btn.text = "+ 添加情绪区间"
	add_btn.pressed.connect(func() -> void:
		var eid := SoulEmotion.IDS[picker.selected]
		if not soul.emotion_ranges.has(eid):
			soul.emotion_ranges[eid] = Vector2(1.0, 10.0)
		populate_emotions_tab(container, entry, on_changed)
		on_changed.call()
	)
	add_row.add_child(add_btn)

	for raw_key in soul.emotion_ranges.keys():
		var eid := StringName(String(raw_key))
		var val: Variant = soul.emotion_ranges[raw_key]
		if not (val is Vector2):
			continue
		var span := val as Vector2
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		container.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s (%s)" % [SoulEmotion.display_name(eid), String(eid)]
		lbl.custom_minimum_size = Vector2(150, 0)
		row.add_child(lbl)

		var min_spin := SpinBox.new()
		min_spin.min_value = 0.0
		min_spin.max_value = 9999.0
		min_spin.step = 0.1
		min_spin.prefix = "0%:"
		min_spin.value = span.x
		min_spin.value_changed.connect(func(v: float) -> void:
			var cur := soul.emotion_ranges[raw_key] as Vector2
			soul.emotion_ranges[raw_key] = Vector2(v, cur.y)
			on_changed.call()
		)
		row.add_child(min_spin)

		var max_spin := SpinBox.new()
		max_spin.min_value = 0.0
		max_spin.max_value = 9999.0
		max_spin.step = 0.1
		max_spin.prefix = "100%:"
		max_spin.value = span.y
		max_spin.value_changed.connect(func(v: float) -> void:
			var cur := soul.emotion_ranges[raw_key] as Vector2
			soul.emotion_ranges[raw_key] = Vector2(cur.x, v)
			on_changed.call()
		)
		row.add_child(max_spin)

		var rm := Button.new()
		rm.text = "删"
		rm.pressed.connect(func() -> void:
			soul.emotion_ranges.erase(raw_key)
			populate_emotions_tab(container, entry, on_changed)
			on_changed.call()
		)
		row.add_child(rm)


static func populate_tooltip_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return
	_add_section_title(container, "Tooltip 文案块（多段用单独一行 --- 分隔）")
	var hint := Label.new()
	hint.text = "可用占位符：{cooldown} {damage} {damage_per_soul} {cast_times} {effect_duration} {shield} {heal} {poison} {burn} {regen}"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	container.add_child(hint)

	var edit := TextEdit.new()
	edit.custom_minimum_size = Vector2(0, 180)
	edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit.text = "\n---\n".join(soul.tooltip_blocks)
	edit.text_changed.connect(func() -> void:
		var parts := edit.text.split("\n---\n")
		var next: Array[String] = []
		for part in parts:
			next.append(part)
		soul.tooltip_blocks = next
		on_changed.call()
	)
	container.add_child(edit)


static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func _add_section_title(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 14)
	parent.add_child(lbl)


static func _add_label(parent: Control, text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	parent.add_child(lbl)
