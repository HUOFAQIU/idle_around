class_name SoulAuraSolver
extends RefCounted


static func recompute(
		board: Array,
		vessels: Array[Dictionary] = [],
		on_board: bool = true,
		weather: WeatherDef = null
) -> void:
	for entry in board:
		_clear_aura(entry)

	if on_board:
		var vessel_ctx := SoulAuraCtx.new(null, board, true, weather)
		_apply_vessels(vessels, vessel_ctx)
		if weather != null:
			weather.apply_aura(SoulAuraCtx.new(null, board, true, weather))

	for entry in board:
		var soul := _soul_of(entry)
		if soul != null:
			soul.compute_auras(SoulAuraCtx.new(entry, board, on_board, weather))

	for entry in board:
		var soul := _soul_of(entry)
		if soul != null:
			soul.compute_derived(SoulAuraCtx.new(entry, board, on_board, weather))


static func _clear_aura(entry: Variant) -> void:
	var attrs := _attrs_of(entry)
	if attrs != null:
		attrs.clear_aura()
	if entry is Object:
		var vars: Variant = (entry as Object).get("tooltip_vars")
		if vars is Dictionary:
			(vars as Dictionary).clear()


static func _apply_vessels(vessels: Array[Dictionary], vessel_ctx: SoulAuraCtx) -> void:
	for v_entry in vessels:
		if not (v_entry is Dictionary):
			continue
		var dict := v_entry as Dictionary
		var vessel := dict.get("vessel", null) as SoulVesselData
		var cname := String(dict.get("container_name", ""))
		if vessel != null and not cname.is_empty():
			vessel.apply_vessel_auras(vessel_ctx, cname)


static func _attrs_of(entry: Variant) -> SoulAttributes:
	if entry is Object:
		var raw: Variant = (entry as Object).get("attributes")
		if raw is SoulAttributes:
			return raw as SoulAttributes
	return null


static func _soul_of(entry: Variant) -> SoulData:
	if entry is SoulData:
		return entry as SoulData
	if entry is Object:
		var raw: Variant = (entry as Object).get("soul")
		if raw is SoulData:
			return raw as SoulData
	return null
