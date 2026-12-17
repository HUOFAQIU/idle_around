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
		var soul := SoulAuraCtx.soul_of(entry)
		if soul != null:
			soul.compute_auras(SoulAuraCtx.new(entry, board, on_board, weather))

	for entry in board:
		var soul := SoulAuraCtx.soul_of(entry)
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
	for entry in vessels:
		var bonuses: Dictionary = entry["bonuses"]
		if bonuses.is_empty():
			continue
		var targets := vessel_ctx.container_entries(entry["container_name"])
		for key in bonuses:
			var value := float(bonuses[key])
			if not is_zero_approx(value):
				for target in targets:
					vessel_ctx.add_to(target, StringName(key), value)


static func _attrs_of(entry: Variant) -> SoulAttributes:
	if entry is Object:
		var raw: Variant = (entry as Object).get("attributes")
		if raw is SoulAttributes:
			return raw as SoulAttributes
	return null
