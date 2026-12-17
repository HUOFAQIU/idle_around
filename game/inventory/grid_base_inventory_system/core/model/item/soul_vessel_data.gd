class_name SoulVesselData
extends ItemData

## 魂器类型；与 ContainerData.vessel_kind 的过滤值对应。
## COMBAT 可以装进角色魂器网格；TOOL 只能放在背包/仓库。
@export_enum("COMBAT", "TOOL") var vessel_kind: String = "COMBAT"
## 内部容器列数
@export var container_columns: int = 6
## 内部容器行数
@export var container_rows: int = 2
## tooltip 效果段落；分隔线由格式化器插入
@export var tooltip_blocks: Array[String] = []
## 容器级属性加成（键见 SoulAttrKeys，如 &"damage": 10.0；作用于本魂器内全部魂灵）
@export var stat_bonuses: Dictionary = {}
## 漂浮在角色身旁的 3D 模型路径（可选；为空时不在战场显示）
@export_file("*.res", "*.tres", "*.mesh", "*.obj") var mesh_3d_path: String = ""
## 3D 魂器模型缩放系数（默认 1.0，对应约 0.60 米标准漂浮高度）
@export_range(0.2, 3.0, 0.05) var visual_scale: float = 1.0

var contents: ContainerData
var _mesh_3d_cache: Mesh
var _mesh_3d_loaded_path: String = ""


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


static func collect_combat_slots(container: ContainerData) -> Array[SoulSlot]:
	var result: Array[SoulSlot] = []
	for vessel in combat_vessels_in(container):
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


static func combat_souls_in(container: ContainerData) -> Array[SoulData]:
	var souls: Array[SoulData] = []
	for slot in collect_combat_slots(container):
		if slot.soul != null:
			souls.append(slot.soul)
	return souls


static func _anchor_in(container: ContainerData, vessel: SoulVesselData) -> Vector2i:
	var grids := container.find_grids_by_item_data(vessel)
	if grids.is_empty():
		return Vector2i(1 << 20, 1 << 20)
	return ContainerData.anchor_of(grids)


func resolve_mesh_3d() -> Mesh:
	if mesh_3d_path.is_empty():
		return null
	if _mesh_3d_cache != null and _mesh_3d_loaded_path == mesh_3d_path:
		return _mesh_3d_cache
	_mesh_3d_loaded_path = mesh_3d_path
	_mesh_3d_cache = ResourceLoader.load(mesh_3d_path) as Mesh
	return _mesh_3d_cache


func make_instance() -> ItemData:
	var copy := duplicate() as SoulVesselData
	copy.contents = copy._clone_contents_from(contents)
	return copy


func activate() -> bool:
	return true


func contains_item(item: ItemData) -> bool:
	if contents == null:
		return false
	for child in contents.items:
		if child == item or child.contains_item(item):
			return true
	return false


func container_kind_tag() -> String:
	return vessel_kind


func ensure_contents() -> ContainerData:
	if contents == null:
		contents = _new_contents()
	return contents


func apply_vessel_auras(ctx: SoulAuraCtx, container_name: String) -> void:
	if ctx == null or stat_bonuses.is_empty():
		return
	var targets := ctx.container_entries(container_name)
	if targets.is_empty():
		return
	for raw_key in stat_bonuses:
		var attr_key := StringName(String(raw_key))
		var val := float(stat_bonuses[raw_key])
		if is_zero_approx(val):
			continue
		for target in targets:
			ctx.add_to(target, attr_key, val)


func soul_damage_bonus() -> float:
	if stat_bonuses.has(SoulAttrKeys.DAMAGE):
		return float(stat_bonuses[SoulAttrKeys.DAMAGE])
	return float(stat_bonuses.get(String(SoulAttrKeys.DAMAGE), 0.0))


func _clone_contents_from(source: ContainerData) -> ContainerData:
	var copy := _new_contents()
	if source == null:
		return copy
	for item in source.items:
		if item == null:
			continue
		var grids := source.find_grids_by_item_data(item)
		if grids.is_empty():
			continue
		var cloned := item.make_instance()
		if copy.try_add_to_grid(cloned, ContainerData.anchor_of(grids)).is_empty():
			if copy.add_item(cloned).is_empty():
				push_warning("魂器「%s」复制时放不下魂灵「%s」" % [item_name, cloned.item_name])
	return copy


func _new_contents() -> ContainerData:
	var types: Array[String] = ["SOUL"]
	var container_name := "vessel_%d" % get_instance_id()
	var data := ContainerData.new(
			container_name, container_columns, container_rows, types
	)
	data.set_owner_item(self)
	return data


func collect_problems() -> Array[String]:
	var problems: Array[String] = []
	if category != "VESSEL":
		problems.append("魂器 %s 的 category 应为 VESSEL：%s" % [content_id, category])
	_check_dimensions(problems)
	if vessel_kind != "COMBAT" and vessel_kind != "TOOL":
		problems.append("魂器 %s 的类型应为 COMBAT / TOOL：%s" % [content_id, vessel_kind])
	if tooltip_blocks.is_empty():
		problems.append("魂器 %s 缺少 tooltip_blocks" % content_id)
	for raw_key in stat_bonuses:
		var attr_key := StringName(String(raw_key))
		if not SoulAttrKeys.is_known(attr_key):
			problems.append("魂器 %s 的 stat_bonuses 包含未知属性键：%s" % [content_id, attr_key])
	return problems


func _check_dimensions(problems: Array[String]) -> void:
	if columns <= 0 or rows <= 0:
		problems.append("魂器 %s 的物品占格必须大于 0：%dx%d" % [content_id, columns, rows])
	if container_columns <= 0 or container_rows <= 0:
		problems.append("魂器 %s 的容器尺寸必须大于 0：%dx%d" % [content_id, container_columns, container_rows])
