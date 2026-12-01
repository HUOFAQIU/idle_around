extends RefCounted

const INVENTORY: GDScript = preload("res://scripts/test_api/inventory.gd")
const SOUL: GDScript = preload("res://scripts/test_api/soul.gd")


static func get_soul_tooltip(
	id: StringName,
	format: TooltipText.Format = TooltipText.Format.PLAIN
) -> String:
	var soul := ModLoader.get_soul(id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % id)
		return ""
	return _format_tooltip(soul.item_name, SoulTooltip.build(soul, format), format)


static func get_equipped_soul_tooltip(
	id: StringName,
	format: TooltipText.Format = TooltipText.Format.PLAIN
) -> String:
	var context: Dictionary = SOUL.equipped_soul_context(id)
	if context.is_empty():
		return get_soul_tooltip(id, format)
	var soul := context["soul"] as SoulData
	var preview := context["preview"] as SoulPreview
	return _format_tooltip(soul.item_name, SoulTooltip.build(soul, format, preview), format)


static func get_vessel_tooltip(
	id: StringName,
	format: TooltipText.Format = TooltipText.Format.PLAIN
) -> String:
	var vessel := ModLoader.get_vessel(id)
	if vessel == null:
		push_warning("TestAPI：魂器不存在 %s" % id)
		return ""
	return _format_tooltip(vessel.item_name, VesselTooltip.build(vessel, format), format)


static func get_equipped_vessel_tooltip(
	vessel_slot: int = 0,
	format: TooltipText.Format = TooltipText.Format.PLAIN
) -> String:
	var vessel: SoulVesselData = INVENTORY.equipped_vessel(vessel_slot)
	if vessel == null:
		return ""
	return _format_tooltip(vessel.item_name, VesselTooltip.build(vessel, format), format)


static func _format_tooltip(
	title: String,
	body: String,
	format: TooltipText.Format
) -> String:
	var shown_title := title
	if format == TooltipText.Format.ANSI:
		shown_title = TooltipText.title_ansi(title)
	return "%s\n%s" % [shown_title, body]
