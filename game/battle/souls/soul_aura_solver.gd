class_name SoulAuraSolver
extends RefCounted


static func recompute(board: Array, vessel_auras: Array = []) -> void:
	for entry in board:
		var attrs := _attrs_of(entry)
		if attrs != null:
			attrs.clear_aura()

	var stage_add: Array[Dictionary] = []
	var stage_mul: Array[Dictionary] = []
	var stage_derived: Array[Dictionary] = []

	for entry in board:
		if entry == null:
			continue
		for aura in _auras_of(entry):
			if aura == null or aura.target_attr == &"":
				continue
			if not aura.prereqs_met(board, entry):
				continue
			var item := {
				"aura": aura,
				"source": entry,
				"is_vessel": false,
				"container_name": "",
				"scope_to_container": false,
			}
			_bucket_item(item, aura.op, stage_add, stage_mul, stage_derived)

	for v_entry in vessel_auras:
		if not v_entry is Dictionary:
			continue
		var dict := v_entry as Dictionary
		var aura := dict.get("aura", null) as SoulAura
		if aura == null or aura.target_attr == &"":
			continue
		var source: Variant = dict.get("source", null)
		if not aura.prereqs_met(board, source):
			continue
		var item := {
			"aura": aura,
			"source": source,
			"is_vessel": true,
			"container_name": String(dict.get("container_name", "")),
			"scope_to_container": bool(dict.get("scope_to_container", true)),
		}
		_bucket_item(item, aura.op, stage_add, stage_mul, stage_derived)

	for item in stage_add:
		_apply_add(item, board)
	for item in stage_mul:
		_apply_mul(item, board)
	for item in stage_derived:
		_apply_derived(item, board)


static func _bucket_item(
	item: Dictionary,
	op: SoulAura.Op,
	stage_add: Array[Dictionary],
	stage_mul: Array[Dictionary],
	stage_derived: Array[Dictionary]
) -> void:
	match op:
		SoulAura.Op.ADD:
			stage_add.append(item)
		SoulAura.Op.MUL:
			stage_mul.append(item)
		SoulAura.Op.DERIVED:
			stage_derived.append(item)


static func _apply_add(item: Dictionary, board: Array) -> void:
	var aura := item["aura"] as SoulAura
	var source: Variant = item["source"]
	var delta := _resolve_aura_value(aura, source, false)
	if is_zero_approx(delta):
		return
	for target in _targets_for(item, board):
		var attrs := _attrs_of(target)
		if attrs != null:
			attrs.add_aura_add(aura.target_attr, delta)


static func _apply_mul(item: Dictionary, board: Array) -> void:
	var aura := item["aura"] as SoulAura
	var source: Variant = item["source"]
	var ratio := _resolve_aura_value(aura, source, false)
	if is_zero_approx(ratio):
		return
	for target in _targets_for(item, board):
		var attrs := _attrs_of(target)
		if attrs != null:
			attrs.add_aura_mul(aura.target_attr, ratio)


static func _apply_derived(item: Dictionary, board: Array) -> void:
	var aura := item["aura"] as SoulAura
	var source: Variant = item["source"]
	var coeff := _resolve_aura_value(aura, source, true)
	if is_zero_approx(coeff):
		return

	var shared_input := 0.0
	var use_shared := false
	if aura.derived_source == SoulAura.DerivedSource.SELF_ATTR:
		var source_attrs := _attrs_of(source)
		if source_attrs != null and aura.source_attr != &"":
			shared_input = source_attrs.get_pre_derived(aura.source_attr)
		use_shared = true
	elif aura.derived_source == SoulAura.DerivedSource.BOARD_COUNT:
		shared_input = float(_count_matching(board, aura.count_filter, source))
		use_shared = true

	for target in _targets_for(item, board):
		var target_attrs := _attrs_of(target)
		if target_attrs == null:
			continue
		var input_val := shared_input
		if not use_shared and aura.source_attr != &"":
			input_val = target_attrs.get_pre_derived(aura.source_attr)
		var derived := aura.apply_rounding(input_val * coeff)
		if not is_zero_approx(derived):
			target_attrs.add_aura_derived(aura.target_attr, derived)


static func _targets_for(item: Dictionary, board: Array) -> Array:
	var aura := item["aura"] as SoulAura
	var source: Variant = item["source"]
	var is_vessel := bool(item["is_vessel"])
	var container_name := String(item["container_name"])
	var scope_to_container := bool(item["scope_to_container"])
	var targets: Array = []

	if not is_vessel and aura.target_filter == null:
		if source != null:
			targets.append(source)
		return targets

	for candidate in board:
		if candidate == null:
			continue
		if is_vessel and scope_to_container and not container_name.is_empty():
			if _container_of(candidate) != container_name:
				continue
		if aura.target_filter == null or aura.target_filter.matches(candidate, source):
			targets.append(candidate)
	return targets


static func _count_matching(board: Array, filter: SoulFilter, source: Variant) -> int:
	var total := 0
	for entry in board:
		if entry == null:
			continue
		if filter == null or filter.matches(entry, source):
			total += 1
	return total


static func _resolve_aura_value(aura: SoulAura, source: Variant, use_pre_derived: bool) -> float:
	if aura.value_attr == &"":
		return aura.value
	var attrs := _attrs_of(source)
	if attrs == null:
		return aura.value
	if use_pre_derived:
		return attrs.get_pre_derived(aura.value_attr, aura.value)
	return attrs.get_base(aura.value_attr, aura.value)


static func _attrs_of(entry: Variant) -> SoulAttributes:
	if entry is Object:
		var raw: Variant = (entry as Object).get("attributes")
		if raw is SoulAttributes:
			return raw as SoulAttributes
	return null


static func _auras_of(entry: Variant) -> Array[SoulAura]:
	var result: Array[SoulAura] = []
	if not entry is Object:
		return result
	var obj := entry as Object
	var direct: Variant = obj.get("auras")
	if direct is Array:
		for item in direct:
			if item is SoulAura:
				result.append(item as SoulAura)
	var soul_raw: Variant = obj.get("soul")
	if soul_raw is Object:
		var soul_auras: Variant = (soul_raw as Object).get("auras")
		if soul_auras is Array:
			for item in soul_auras:
				if item is SoulAura:
					result.append(item as SoulAura)
	return result


static func _container_of(entry: Variant) -> String:
	if entry is Object:
		var slot: Variant = (entry as Object).get("slot")
		if slot is Object:
			return String((slot as Object).get("container_name"))
	return ""
