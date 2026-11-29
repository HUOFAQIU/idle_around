@tool
extends RefCounted

const IO_SCRIPT := preload("res://engine_tools/soul_studio/soul_studio_io.gd")
const CARDS_UI := preload("res://engine_tools/soul_studio/soul_cards_ui.gd")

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
	for stype in CARDS_UI.SOUL_TYPES:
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

	_build_attribute_table(container, entry, soul, on_changed)


static func _build_attribute_table(
	container: VBoxContainer,
	entry: Dictionary,
	soul: SoulData,
	on_changed: Callable
) -> void:
	var card := CARDS_UI.make_card(Color(0.36, 0.72, 0.96, 1.0))
	container.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	box.add_child(top)
	top.add_child(CARDS_UI.make_badge("ATTRIBUTE TABLE（base_attributes）", Color(0.55, 0.85, 1.0)))

	var attr_picker := OptionButton.new()
	for i in range(SoulAttrKeys.ALL_KEYS.size()):
		var k := SoulAttrKeys.ALL_KEYS[i]
		attr_picker.add_item("%s (%s)" % [SoulAttrKeys.display_name(k), String(k)], i)
	top.add_child(attr_picker)

	var add_btn := Button.new()
	add_btn.text = "+ 添加属性"
	add_btn.pressed.connect(func() -> void:
		var k := SoulAttrKeys.ALL_KEYS[attr_picker.selected]
		if not soul.base_attributes.has(k):
			soul.base_attributes[k] = 0.0
		populate_basic_tab(container, entry, on_changed)
		on_changed.call()
	)
	top.add_child(add_btn)

	if soul.base_attributes.is_empty():
		var empty := Label.new()
		empty.text = "（无基础属性；纯单位被动魂灵或待配置）"
		empty.modulate = Color(0.65, 0.70, 0.78)
		box.add_child(empty)
		return

	var table := GridContainer.new()
	table.columns = 4
	table.add_theme_constant_override("h_separation", 10)
	table.add_theme_constant_override("v_separation", 4)
	box.add_child(table)

	for hdr in ["属性键", "基础值", "情绪区间", "操作"]:
		var h := Label.new()
		h.text = hdr
		h.modulate = Color(0.72, 0.78, 0.88)
		table.add_child(h)

	for raw_k in soul.base_attributes.keys():
		var attr_k := StringName(String(raw_k))
		var name_lbl := Label.new()
		name_lbl.text = "%s (%s)" % [SoulAttrKeys.display_name(attr_k), String(attr_k)]
		name_lbl.custom_minimum_size = Vector2(170, 0)
		table.add_child(name_lbl)

		var spin := SpinBox.new()
		spin.min_value = -9999.0
		spin.max_value = 9999.0
		spin.step = 0.1
		spin.value = float(soul.base_attributes[raw_k])
		spin.value_changed.connect(func(v: float) -> void:
			soul.base_attributes[raw_k] = v
			on_changed.call()
		)
		table.add_child(spin)

		var emo_lbl := Label.new()
		emo_lbl.text = _emotion_span_hint(soul, attr_k)
		emo_lbl.modulate = Color(0.62, 0.86, 0.72) if emo_lbl.text != "—" else Color(0.55, 0.58, 0.65)
		table.add_child(emo_lbl)

		var rm := Button.new()
		rm.text = "删"
		rm.pressed.connect(func() -> void:
			soul.base_attributes.erase(raw_k)
			populate_basic_tab(container, entry, on_changed)
			on_changed.call()
		)
		table.add_child(rm)


static func _emotion_span_hint(soul: SoulData, attr_key: StringName) -> String:
	for emo_id in SoulEmotion.IDS:
		if SoulAttrKeys.from_emotion(emo_id) != attr_key:
			continue
		var raw: Variant = SoulEmotion.dict_get(soul.emotion_ranges, emo_id, null)
		if raw is Vector2:
			var span := raw as Vector2
			return "%s ~ %s" % [TooltipText.format_number(span.x), TooltipText.format_number(span.y)]
	return "—"


static func populate_steps_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return
	CARDS_UI.build_ability_list_editor(
		container,
		soul.abilities,
		func() -> void: populate_steps_tab(container, entry, on_changed),
		on_changed
	)


static func populate_triggers_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return
	CARDS_UI.build_aura_list_editor(
		container,
		soul.auras,
		func() -> void: populate_triggers_tab(container, entry, on_changed),
		on_changed,
		false
	)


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
