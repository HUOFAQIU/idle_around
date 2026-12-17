class_name SoulPreview
extends RefCounted

var attributes: SoulAttributes = SoulAttributes.new()
var unit_damage_bonus: float = 0.0
var is_dynamic: bool = false
var vars: Dictionary = {}


static func base_for(soul: SoulData) -> SoulPreview:
	var preview := SoulPreview.new()
	if soul == null:
		return preview
	var entry := _make_entry(soul, null, "", 0, maxi(soul.get_shape().x, 1))
	SoulAuraSolver.recompute([entry], [], false)
	preview.attributes = entry.attributes
	_merge_vars(preview, entry.tooltip_vars, soul)
	return preview


static func for_runtime(runtime: SoulRuntime) -> SoulPreview:
	var preview := SoulPreview.new()
	if runtime == null:
		return preview
	preview.attributes = runtime.attributes
	preview.is_dynamic = true
	if runtime.owner_unit != null and runtime.owner_unit.asc != null:
		var attr := runtime.owner_unit.asc.get_attribute("damage_bonus")
		if attr != null:
			preview.unit_damage_bonus = maxf(attr.current_value, 0.0)
	_merge_vars(preview, runtime.tooltip_vars, runtime.combat_soul)
	return preview


static func for_vessels(
		target_soul: SoulData,
		vessels: Array[SoulVesselData]
) -> SoulPreview:
	var preview := SoulPreview.new()
	if target_soul == null:
		return preview
	preview.is_dynamic = true

	var entries: Array[PreviewEntry] = []
	var board_souls: Array[SoulData] = []
	var vessel_entries: Array[Dictionary] = []
	var target_entry: PreviewEntry = null

	for v_idx in vessels.size():
		var vessel := vessels[v_idx]
		if vessel == null:
			continue
		var container := vessel.ensure_contents()
		var cname := container.container_name if not container.container_name.is_empty() else "preview_vessel_%d" % v_idx
		vessel_entries.append({
			"container_name": cname,
			"bonuses": vessel.stat_bonuses,
		})
		var fallback_col: int = 0
		for item in container.items:
			if not (item is SoulData):
				continue
			var s := item as SoulData
			board_souls.append(s)
			var grids := container.find_grids_by_item_data(s)
			var col := ContainerData.anchor_of(grids).x if not grids.is_empty() else fallback_col
			var w := maxi(s.get_shape().x, 1)
			fallback_col = col + w
			var entry := _make_entry(s, vessel, cname, col, w)
			entries.append(entry)
			if s == target_soul:
				target_entry = entry

	if target_entry == null:
		target_entry = _make_entry(target_soul, null, "preview_detached", 0, maxi(target_soul.get_shape().x, 1))
		entries.append(target_entry)
		board_souls.append(target_soul)

	SoulAuraSolver.recompute(entries, vessel_entries, true)
	preview.attributes = target_entry.attributes
	preview.unit_damage_bonus = _passive_damage_bonus(board_souls)
	_merge_vars(preview, target_entry.tooltip_vars, target_soul)
	return preview


static func _merge_vars(preview: SoulPreview, runtime_vars: Dictionary, soul: SoulData) -> void:
	preview.vars.clear()
	for k in runtime_vars:
		preview.vars[k] = runtime_vars[k]
	if soul != null:
		for k in soul.tooltip_vars(preview):
			preview.vars[k] = soul.tooltip_vars(preview)[k]


static func _make_entry(
		soul: SoulData,
		vessel: SoulVesselData,
		container_name: String,
		column: int,
		width: int
) -> PreviewEntry:
	var entry := PreviewEntry.new()
	entry.soul = soul
	entry.slot = SoulSlot.new()
	entry.slot.soul = soul
	entry.slot.vessel = vessel
	entry.slot.container_name = container_name
	entry.slot.column = column
	entry.slot.width = width
	entry.attributes = SoulAttributes.new()
	entry.attributes.seed_from_soul(soul, soul.base_attributes)
	return entry


static func _passive_damage_bonus(board_souls: Array[SoulData]) -> float:
	var bonus: float = 0.0
	for soul in board_souls:
		if soul == null:
			continue
		for effect in soul.passive_effects():
			if effect == null:
				continue
			for modifier in effect.modifiers:
				if (
						modifier != null
						and modifier.attribute_name == "damage_bonus"
						and modifier.operation == CombatStatModifier.Operation.ADD
				):
					bonus += modifier.magnitude
	return maxf(bonus, 0.0)


func has_damage() -> bool:
	return attributes.has_key(SoulAttrKeys.DAMAGE)


func total_damage() -> float:
	if not has_damage():
		return 0.0
	return maxf(attributes.get_value(SoulAttrKeys.DAMAGE) + unit_damage_bonus, 0.0)


func value(key: StringName, fallback: float = 0.0) -> float:
	return attributes.get_value(key, fallback)


class PreviewEntry:
	extends RefCounted

	var soul: SoulData
	var slot: SoulSlot
	var attributes: SoulAttributes
	var tooltip_vars: Dictionary = {}
