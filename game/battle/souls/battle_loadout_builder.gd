class_name BattleLoadoutBuilder
extends RefCounted


static func from_grid(grid: ContainerData, ordered: Array[SoulVesselData]) -> Snapshot:
	var result := Snapshot.new()
	for vessel in ordered:
		result.add_vessel(vessel, ContainerData.anchor_of(grid.find_grids_by_item_data(vessel)))
	for slot in collect_combat_slots(ordered):
		_capture(result, slot)
	return result


static func from_slots(slots: Array[SoulSlot]) -> Snapshot:
	var result := Snapshot.new()
	for source in slots:
		if source == null or source.soul == null:
			continue
		if source.vessel != null and not result.anchors.has(source.vessel):
			result.add_vessel(source.vessel, Vector2i(-1, -1))
		var slot := SoulSlot.new()
		slot.soul = source.soul
		slot.vessel = source.vessel
		slot.container_name = source.container_name
		slot.column = source.column
		slot.width = source.width
		_capture(result, slot)
	return result


static func _capture(result: Snapshot, slot: SoulSlot) -> void:
	if slot.vessel != null:
		slot.vessel_bonuses = slot.vessel.stat_bonuses.duplicate(true)
	result.slots.append(slot)
	var source := slot.soul
	# why: 让技能与事件回调绑定本场脚本接收者，保留原实例给槽位、界面及运行时索引。
	var input := source.duplicate(false) as SoulData
	input.base_attributes = source.base_attributes.duplicate(true)
	input.emotions = source.emotions.duplicate(true)
	input.emotion_ranges = source.emotion_ranges.duplicate(true)
	input.types = source.types.duplicate()
	input.tags = source.tags.duplicate()
	result.inputs.append(input)


static func collect_combat_slots(vessels: Array[SoulVesselData]) -> Array[SoulSlot]:
	var result: Array[SoulSlot] = []
	for vessel in vessels:
		var vessel_contents := vessel.ensure_contents()
		var entries: Array[Dictionary] = []
		for item in vessel_contents.items:
			if not (item is SoulData):
				continue
			var soul := item as SoulData
			var grids := vessel_contents.find_grids_by_item_data(soul)
			var anchor := ContainerData.anchor_of(grids) if not grids.is_empty() else Vector2i.ZERO
			entries.append({"soul": soul, "anchor": anchor})
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var aa: Vector2i = a["anchor"]
			var ba: Vector2i = b["anchor"]
			if aa.x == ba.x:
				return aa.y < ba.y
			return aa.x < ba.x
		)
		for entry in entries:
			var soul: SoulData = entry["soul"]
			var anchor: Vector2i = entry["anchor"]
			var slot := SoulSlot.new()
			slot.soul = soul
			slot.vessel = vessel
			slot.container_name = vessel_contents.container_name
			slot.column = anchor.x
			slot.width = maxi(soul.get_shape().x, 1)
			result.append(slot)
	return result


class Snapshot:
	var slots: Array[SoulSlot] = []
	var inputs: Array[SoulData] = []
	var vessels: Array[SoulVesselData] = []
	var anchors: Dictionary[SoulVesselData, Vector2i] = {}
	var meshes: Dictionary[SoulVesselData, Mesh] = {}
	var scales: Dictionary[SoulVesselData, float] = {}

	func add_vessel(vessel: SoulVesselData, anchor: Vector2i) -> void:
		vessels.append(vessel)
		anchors[vessel] = anchor
		meshes[vessel] = vessel.resolve_mesh_3d()
		scales[vessel] = vessel.visual_scale
