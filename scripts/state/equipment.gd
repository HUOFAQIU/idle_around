class_name Equipment
extends RefCounted


static func vessel_grid() -> ContainerData:
	return ContainerRepository.instance.get_container(ContainerIds.VESSEL_GRID)


static func is_combat_container(container: ContainerData) -> bool:
	var grid := vessel_grid()
	if container == null or grid == null:
		return false
	if container == grid:
		return true
	var owner := container.get_owner_item() as SoulVesselData
	return (
			owner != null and owner.contents == container
			and owner.vessel_kind == "COMBAT" and grid.has_item(owner)
	)


static func equipped_vessels() -> Array[SoulVesselData]:
	return combat_vessels_in(vessel_grid())


static func vessel_at(index: int) -> SoulVesselData:
	var vessels := equipped_vessels()
	return vessels[index] if index >= 0 and index < vessels.size() else null


static func find_soul(id: StringName) -> SoulData:
	for vessel in equipped_vessels():
		for item in vessel.ensure_contents().items:
			if item is SoulData and item.content_id == id:
				return item as SoulData
	return null


static func combat_vessels_in(container: ContainerData) -> Array[SoulVesselData]:
	var vessels: Array[SoulVesselData] = []
	if container == null:
		return vessels
	for item in container.items:
		if not item is SoulVesselData:
			continue
		var vessel := item as SoulVesselData
		if vessel.vessel_kind == "COMBAT":
			vessels.append(vessel)
	vessels.sort_custom(func(a: SoulVesselData, b: SoulVesselData) -> bool:
		var a_anchor := _anchor_in(container, a)
		var b_anchor := _anchor_in(container, b)
		if a_anchor.y == b_anchor.y:
			return a_anchor.x < b_anchor.x
		return a_anchor.y < b_anchor.y
	)
	return vessels


static func _anchor_in(container: ContainerData, vessel: SoulVesselData) -> Vector2i:
	var grids := container.find_grids_by_item_data(vessel)
	if grids.is_empty():
		return Vector2i(1 << 20, 1 << 20)
	return ContainerData.anchor_of(grids)
