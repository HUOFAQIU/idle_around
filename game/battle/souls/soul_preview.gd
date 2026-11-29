class_name SoulPreview
extends RefCounted


class PreviewEntry:
	extends RefCounted

	var soul: SoulData
	var slot: SoulSlot
	var attributes: SoulAttributes


var attributes: SoulAttributes = SoulAttributes.new()
var unit_damage_bonus: float = 0.0
var is_dynamic: bool = false


func has_damage() -> bool:
	return attributes.has_key(SoulAttrKeys.DAMAGE)


func total_damage() -> float:
	if not has_damage():
		return 0.0
	return maxf(attributes.get_value(SoulAttrKeys.DAMAGE) + unit_damage_bonus, 0.0)


func value(key: StringName, fallback: float = 0.0) -> float:
	return attributes.get_value(key, fallback)


func bonus_per_matching_soul(soul: SoulData) -> float:
	if soul == null:
		return 0.0
	for aura in soul.auras:
		if (
			aura != null
			and aura.op == SoulAura.Op.DERIVED
			and aura.derived_source == SoulAura.DerivedSource.BOARD_COUNT
			and aura.target_attr == SoulAttrKeys.DAMAGE
		):
			return aura.value
	return 0.0


static func base_for(soul: SoulData) -> SoulPreview:
	var preview := SoulPreview.new()
	if soul != null:
		preview.attributes.seed_from_soul(soul, soul.base_attributes)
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
	return preview


static func for_vessels(
	target_soul: SoulData,
	vessels: Array[SoulVesselData]
) -> SoulPreview:
	var preview := SoulPreview.new()
	if target_soul == null:
		return preview
	preview.is_dynamic = true

	var entries: Array = []
	var board_souls: Array[SoulData] = []
	var vessel_auras: Array[Dictionary] = []
	var target_entry: PreviewEntry = null

	for v_idx in vessels.size():
		var vessel := vessels[v_idx]
		if vessel == null:
			continue
		var container := vessel.ensure_contents()
		var cname := container.container_name if not container.container_name.is_empty() else "preview_vessel_%d" % v_idx
		for aura in vessel.vessel_auras:
			if aura != null:
				vessel_auras.append({
					"container_name": cname,
					"aura": aura,
					"scope_to_container": true,
				})
		var fallback_col := 0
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

	SoulAuraSolver.recompute(entries, vessel_auras)
	preview.attributes = target_entry.attributes
	preview.unit_damage_bonus = _passive_damage_bonus(board_souls)
	return preview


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
	var bonus := 0.0
	for soul in board_souls:
		var passive := soul as PassiveSoulData
		if passive == null:
			continue
		for effect in passive.passive_effects:
			if effect == null:
				continue
			for modifier in effect.modifiers:
				if (
					modifier != null
					and modifier.attribute_name == "damage_bonus"
					and modifier.operation == GameplayEffectModifier.Operation.ADD
				):
					bonus += modifier.magnitude
	return maxf(bonus, 0.0)
