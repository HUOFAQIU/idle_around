@tool
extends RefCounted

const IO_SCRIPT := preload("res://engine_tools/workbench/soul/soul_studio_io.gd")
const CARDS_UI := preload("res://engine_tools/workbench/soul/soul_cards_ui.gd")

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
	IO_SCRIPT.ensure_writable_soul(soul)

	var id_card := CARDS_UI.make_card(Color(0.45, 0.78, 0.98, 1.0))
	container.add_child(id_card)
	var id_box := VBoxContainer.new()
	id_box.add_theme_constant_override("separation", 8)
	id_card.add_child(id_box)
	var id_head := HBoxContainer.new()
	id_box.add_child(id_head)
	id_head.add_child(CARDS_UI.make_badge("基础身份", Color(0.45, 0.78, 0.98, 1.0)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	id_box.add_child(grid)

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

	_build_use_rings_editor(container, entry, soul, on_changed)

	_build_tag_editor(
		container,
		"语义类型（Soul.types.*）",
		"Soul.types.",
		CARDS_UI.SOUL_TYPES,
		soul.types,
		func(next: Array[StringName]) -> void: soul.types = next,
		PackedStringArray(),
		on_changed
	)
	_build_tag_editor(
		container,
		"效果标签（Soul.tags.*）",
		"Soul.tags.",
		EFFECT_TAGS,
		soul.tags,
		func(next: Array[StringName]) -> void: soul.tags = next,
		PackedStringArray(["Soul.tags.Small", "Soul.tags.Medium", "Soul.tags.Large"]),
		on_changed
	)

	_build_attribute_table(container, entry, soul, on_changed)


static func _build_use_rings_editor(
	container: VBoxContainer,
	entry: Dictionary,
	soul: SoulData,
	on_changed: Callable
) -> void:
	var card := CARDS_UI.make_card(Color(0.32, 0.84, 0.96, 1.0))
	container.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	head.add_child(CARDS_UI.make_badge("使用范围（use_rings）", Color(0.35, 0.86, 1.0, 1.0)))

	var summary := Label.new()
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.text = "当前：%s" % soul.use_ring_label()
	summary.modulate = Color(0.82, 0.92, 1.0, 1.0)
	head.add_child(summary)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 4)
	box.add_child(preset_row)
	for preset in [
		["无限", 0],
		["近环", NineRings.NEAR_RINGS_MASK],
		["中环", NineRings.MID_RINGS_MASK],
		["远环", NineRings.FAR_RINGS_MASK],
		["近+中", NineRings.NEAR_RINGS_MASK | NineRings.MID_RINGS_MASK],
	]:
		var pb := Button.new()
		pb.text = String(preset[0])
		pb.focus_mode = Control.FOCUS_NONE
		var p_mask: int = int(preset[1])
		pb.pressed.connect(func() -> void:
			soul.use_rings = p_mask
			populate_basic_tab(container, entry, on_changed)
			on_changed.call()
		)
		preset_row.add_child(pb)

	var ring_row := HBoxContainer.new()
	ring_row.add_theme_constant_override("separation", 4)
	box.add_child(ring_row)
	var cur_mask := soul.use_ring_mask()
	for r in range(1, NineRings.RING_COUNT + 1):
		var bit := 1 << (r - 1)
		var btn := Button.new()
		btn.text = NineRings.ring_name(r)
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.button_pressed = (cur_mask & bit) != 0
		var tier_col := Color(0.35, 0.86, 1.0) if r <= 3 else (Color(1.0, 0.84, 0.35) if r <= 6 else Color(1.0, 0.54, 0.38))
		btn.modulate = tier_col if btn.button_pressed else Color(0.75, 0.80, 0.88)
		btn.toggled.connect(func(on: bool) -> void:
			var next_mask := soul.use_ring_mask()
			if on:
				next_mask |= bit
			else:
				next_mask &= ~bit
			if next_mask == NineRings.ALL_RINGS_MASK:
				next_mask = 0
			soul.use_rings = next_mask
			summary.text = "当前：%s" % soul.use_ring_label()
			btn.modulate = tier_col if on else Color(0.75, 0.80, 0.88)
			if next_mask == 0 and on:
				populate_basic_tab(container, entry, on_changed)
			on_changed.call()
		)
		ring_row.add_child(btn)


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
		rm.add_theme_color_override("font_color", Color(0.95, 0.36, 0.36, 1.0))
		rm.add_theme_color_override("font_hover_color", Color(1.0, 0.55, 0.55, 1.0))
		rm.add_theme_color_override("font_pressed_color", Color(0.82, 0.24, 0.24, 1.0))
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
	IO_SCRIPT.ensure_writable_soul(soul)
	CARDS_UI.build_ability_list_editor(
		container,
		soul.abilities,
		func() -> void: populate_steps_tab(container, entry, on_changed),
		on_changed,
		"",
		func(next: Array[SoulAbility]) -> void: soul.abilities = next
	)


static func populate_triggers_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return
	IO_SCRIPT.ensure_writable_soul(soul)
	CARDS_UI.build_aura_list_editor(
		container,
		soul.auras,
		func() -> void: populate_triggers_tab(container, entry, on_changed),
		on_changed,
		false,
		"",
		func(next: Array[SoulAura]) -> void: soul.auras = next
	)


static func populate_emotions_tab(container: VBoxContainer, entry: Dictionary, on_changed: Callable) -> void:
	_clear(container)
	var soul := entry.get("soul") as SoulData
	if soul == null:
		return
	IO_SCRIPT.ensure_writable_soul(soul)
	var emo_card := CARDS_UI.make_card(Color(0.75, 0.58, 0.96, 1.0))
	container.add_child(emo_card)
	var emo_box := VBoxContainer.new()
	emo_box.add_theme_constant_override("separation", 10)
	emo_card.add_child(emo_box)
	var emo_head := HBoxContainer.new()
	emo_box.add_child(emo_head)
	emo_head.add_child(CARDS_UI.make_badge("情绪区间（emotion_ranges）", Color(0.75, 0.58, 0.96, 1.0)))

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	emo_box.add_child(add_row)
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
		emo_box.add_child(row)
		var lbl := Label.new()
		lbl.text = "%s (%s)" % [SoulEmotion.display_name(eid), String(eid)]
		lbl.custom_minimum_size = Vector2(150, 0)
		row.add_child(lbl)

		var min_spin := SpinBox.new()
		min_spin.min_value = 0.0
		min_spin.max_value = 9999.0
		min_spin.step = 0.1
		min_spin.prefix = "0%:"
		min_spin.custom_minimum_size = Vector2(138, 0)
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
		max_spin.custom_minimum_size = Vector2(146, 0)
		max_spin.value = span.y
		max_spin.value_changed.connect(func(v: float) -> void:
			var cur := soul.emotion_ranges[raw_key] as Vector2
			soul.emotion_ranges[raw_key] = Vector2(cur.x, v)
			on_changed.call()
		)
		row.add_child(max_spin)

		var rm := Button.new()
		rm.text = "删"
		rm.add_theme_color_override("font_color", Color(0.95, 0.36, 0.36, 1.0))
		rm.add_theme_color_override("font_hover_color", Color(1.0, 0.55, 0.55, 1.0))
		rm.add_theme_color_override("font_pressed_color", Color(0.82, 0.24, 0.24, 1.0))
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
	IO_SCRIPT.ensure_writable_soul(soul)
	var tip_card := CARDS_UI.make_card(Color(0.42, 0.85, 0.65, 1.0))
	container.add_child(tip_card)
	var tip_box := VBoxContainer.new()
	tip_box.add_theme_constant_override("separation", 8)
	tip_card.add_child(tip_box)
	var tip_head := HBoxContainer.new()
	tip_box.add_child(tip_head)
	tip_head.add_child(CARDS_UI.make_badge("Tooltip 文案块（多段用单独一行 --- 分隔）", Color(0.42, 0.85, 0.65, 1.0)))
	var hint := Label.new()
	hint.text = "可用占位符：{cooldown} {damage} {damage_per_soul} {cast_times} {effect_duration} {shield} {heal} {poison} {burn} {regen}"
	hint.modulate = Color(0.72, 0.78, 0.86)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_box.add_child(hint)

	var edit := TextEdit.new()
	edit.custom_minimum_size = Vector2(0, 220)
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
	tip_box.add_child(edit)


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


static func _make_tag_pill_style(active: bool, accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.22) if active else Color(0.14, 0.16, 0.20, 0.90)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.85) if active else Color(0.30, 0.34, 0.42, 0.80)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	return sb


static func _build_tag_editor(
	container: VBoxContainer,
	title: String,
	prefix: String,
	preset_tags: Array[StringName],
	initial_arr: Array[StringName],
	apply_arr: Callable,
	skip_tags: PackedStringArray,
	on_changed: Callable
) -> void:
	var is_types := prefix == "Soul.types."
	var accent := Color(0.45, 0.78, 0.98, 1.0) if is_types else Color(0.95, 0.68, 0.36, 1.0)
	var card := CARDS_UI.make_card(accent)
	container.add_child(card)

	var card_box := VBoxContainer.new()
	card_box.add_theme_constant_override("separation", 8)
	card.add_child(card_box)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	card_box.add_child(header)
	header.add_child(CARDS_UI.make_badge(title, accent))

	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 6)
	card_box.add_child(flow)

	var init_copy: Array[StringName] = []
	for item in initial_arr:
		if not init_copy.has(item):
			init_copy.append(item)
	var state := {"arr": init_copy}

	var listed: Dictionary = {}
	var add_cb := func(tag_id: StringName, removable: bool = true) -> void:
		if listed.has(tag_id):
			return
		var pill := PanelContainer.new()
		var checked := (state["arr"] as Array[StringName]).has(tag_id)
		pill.add_theme_stylebox_override("panel", _make_tag_pill_style(checked, accent))

		var item_box := HBoxContainer.new()
		item_box.add_theme_constant_override("separation", 4)
		pill.add_child(item_box)

		var cb := CheckBox.new()
		cb.text = String(tag_id).trim_prefix(prefix)
		cb.button_pressed = checked
		cb.focus_mode = Control.FOCUS_NONE
		cb.toggled.connect(func(on: bool) -> void:
			var next: Array[StringName] = (state["arr"] as Array[StringName]).duplicate()
			if on and not next.has(tag_id):
				next.append(tag_id)
			elif not on:
				next.erase(tag_id)
			state["arr"] = next
			pill.add_theme_stylebox_override("panel", _make_tag_pill_style(on, accent))
			apply_arr.call(next)
			on_changed.call()
		)
		item_box.add_child(cb)
		if removable:
			var rm := Button.new()
			rm.text = "×"
			rm.flat = true
			rm.focus_mode = Control.FOCUS_NONE
			rm.custom_minimum_size = Vector2(20, 20)
			rm.tooltip_text = "删除此项"
			rm.add_theme_color_override("font_color", Color(0.95, 0.36, 0.36, 1.0))
			rm.add_theme_color_override("font_hover_color", Color(1.0, 0.55, 0.55, 1.0))
			rm.add_theme_color_override("font_pressed_color", Color(0.82, 0.24, 0.24, 1.0))
			rm.pressed.connect(func() -> void:
				var next: Array[StringName] = (state["arr"] as Array[StringName]).duplicate()
				next.erase(tag_id)
				state["arr"] = next
				apply_arr.call(next)
				listed.erase(tag_id)
				flow.remove_child(pill)
				pill.queue_free()
				on_changed.call()
			)
			item_box.add_child(rm)
		listed[tag_id] = {"cb": cb, "pill": pill}
		flow.add_child(pill)

	for preset_tag in preset_tags:
		add_cb.call(preset_tag)
	for existing_tag in (state["arr"] as Array[StringName]):
		var s := String(existing_tag)
		if skip_tags.has(s):
			continue
		add_cb.call(existing_tag, true)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 6)
	card_box.add_child(add_row)

	var input := LineEdit.new()
	input.placeholder_text = "输入英文 PascalCase（如 Beast）"
	input.custom_minimum_size = Vector2(260, 0)
	add_row.add_child(input)

	var add_btn := Button.new()
	add_btn.text = "+ 添加"
	add_row.add_child(add_btn)

	var err_lbl := Label.new()
	err_lbl.visible = false
	err_lbl.add_theme_color_override("font_color", Color(0.95, 0.45, 0.45, 1.0))
	add_row.add_child(err_lbl)

	var submit := func(_raw: String = "") -> void:
		var raw := input.text.strip_edges()
		if raw.is_empty():
			return
		var suffix := raw.trim_prefix(prefix)
		if not ContentNaming.is_valid_tag(suffix):
			err_lbl.text = "仅支持英文 PascalCase（例：Beast）"
			err_lbl.visible = true
			return
		var full_tag := StringName(prefix + suffix)
		if skip_tags.has(String(full_tag)):
			err_lbl.text = "尺寸标签请在上方下拉框选择"
			err_lbl.visible = true
			return
		err_lbl.visible = false
		input.text = ""
		var next: Array[StringName] = (state["arr"] as Array[StringName]).duplicate()
		if not next.has(full_tag):
			next.append(full_tag)
		state["arr"] = next
		apply_arr.call(next)
		if listed.has(full_tag):
			var entry_ui: Dictionary = listed[full_tag]
			var existing_cb := entry_ui.get("cb") as CheckBox
			var existing_pill := entry_ui.get("pill") as PanelContainer
			if existing_cb != null:
				existing_cb.set_pressed_no_signal(true)
			if existing_pill != null:
				existing_pill.add_theme_stylebox_override("panel", _make_tag_pill_style(true, accent))
		else:
			add_cb.call(full_tag, true)
		on_changed.call()

	add_btn.pressed.connect(submit)
	input.text_submitted.connect(submit)
