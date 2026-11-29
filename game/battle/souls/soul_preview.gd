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


static func for_board(
	target_soul: SoulData,
	vessel: SoulVesselData,
	board_souls: Array[SoulData]
) -> SoulPreview:
	var preview := SoulPreview.new()
	if target_soul == null:
		return preview
	preview.is_dynamic = true

	var entries: Array = []
	var target_entry: PreviewEntry = null
	var target_container := "preview_vessel"
	var seen_target := false
	for i in board_souls.size():
		var s := board_souls[i]
		if s == null:
			continue
		var entry := PreviewEntry.new()
		entry.soul = s
		entry.slot = SoulSlot.new()
		entry.slot.soul = s
		entry.slot.column = i
		entry.slot.width = maxi(s.get_shape().x, 1)
		if s == target_soul:
			entry.slot.container_name = target_container
			entry.slot.vessel = vessel
			target_entry = entry
			seen_target = true
		else:
			entry.slot.container_name = "other"
		entry.attributes = SoulAttributes.new()
		entry.attributes.seed_from_soul(s, s.base_attributes)
		entries.append(entry)

	if not seen_target:
		target_entry = PreviewEntry.new()
		target_entry.soul = target_soul
		target_entry.slot = SoulSlot.new()
		target_entry.slot.soul = target_soul
		target_entry.slot.container_name = target_container
		target_entry.slot.vessel = vessel
		target_entry.attributes = SoulAttributes.new()
		target_entry.attributes.seed_from_soul(target_soul, target_soul.base_attributes)
		entries.append(target_entry)

	var vessel_auras: Array[Dictionary] = []
	if vessel != null:
		for aura in vessel.vessel_auras:
			if aura != null:
				vessel_auras.append({
					"container_name": target_container,
					"aura": aura,
					"scope_to_container": true,
				})

	SoulAuraSolver.recompute(entries, vessel_auras)
	preview.attributes = target_entry.attributes
	preview.unit_damage_bonus = _passive_damage_bonus(board_souls)
	return preview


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
