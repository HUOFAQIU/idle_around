class_name ModInjectionApplier extends RefCounted

const ContentKindScript: GDScript = preload("res://scripts/content/content_kind.gd")

var _get_by_id_fn: Callable
var _mod_error_fn: Callable


func _init(get_by_id_fn: Callable, mod_error_fn: Callable) -> void:
	_get_by_id_fn = get_by_id_fn
	_mod_error_fn = mod_error_fn


func apply_all(loaded_mods: Array[ModInfo]) -> void:
	for mod in loaded_mods:
		if not mod.is_loaded():
			continue
		for spec in mod.manifest.injections:
			_apply_one(mod, spec)


func _apply_one(mod: ModInfo, spec: Dictionary) -> void:
	var target_kind := String(spec.get("target_kind", ""))
	var target_id := StringName(String(spec.get("target_id", "")))
	var pool_name := String(spec.get("pool", ""))
	if target_kind.is_empty() or target_id.is_empty() or pool_name.is_empty():
		_mod_error_fn.call(mod, "injection 缺少 target_kind / target_id / pool")
		return
	for key in ["target_id", "monster_id", "soul_id", "item_id"]:
		var id := StringName(String(spec.get(key, "")))
		if not ModContentValidator.can_reference(mod, id):
			_mod_error_fn.call(mod, "injection 只能引用 Core 或本包：%s" % id)
			return
	match target_kind:
		"map":
			_inject_map(mod, target_id, pool_name, spec)
		"monster":
			_inject_monster(mod, target_id, pool_name, spec)
		_:
			_mod_error_fn.call(mod, "injection 不支持的 target_kind：%s" % target_kind)


func _inject_map(mod: ModInfo, target_id: StringName, pool_name: String, spec: Dictionary) -> void:
	var map_data := _get_by_id_fn.call(ContentKindScript.Kind.MAP, target_id) as MapData
	if map_data == null:
		_mod_error_fn.call(mod, "injection 找不到目标地图：%s" % target_id)
		return
	match pool_name:
		"mob_pool", "elite_pool":
			_inject_map_spawn(mod, map_data, pool_name, spec)
		"mob_loot":
			var table := _ensure_map_loot(map_data, "mob_loot")
			_inject_loot_entry(mod, table, "%s.mob_loot" % target_id, spec)
		"elite_loot":
			var table := _ensure_map_loot(map_data, "elite_loot")
			_inject_loot_entry(mod, table, "%s.elite_loot" % target_id, spec)
		"boss_loot":
			var table := _ensure_map_loot(map_data, "boss_loot")
			_inject_loot_entry(mod, table, "%s.boss_loot" % target_id, spec)
		_:
			_mod_error_fn.call(mod, "地图 injection 不支持的 pool：%s" % pool_name)


func _inject_monster(
		mod: ModInfo,
		target_id: StringName,
		pool_name: String,
		spec: Dictionary
) -> void:
	var monster := _get_by_id_fn.call(ContentKindScript.Kind.MONSTER, target_id) as MonsterData
	if monster == null:
		_mod_error_fn.call(mod, "injection 找不到目标怪物：%s" % target_id)
		return
	match pool_name:
		"soul_entries":
			_inject_monster_soul(mod, monster, spec)
		"extra_loot":
			if monster.extra_loot == null:
				monster.extra_loot = LootTable.new()
			_inject_loot_entry(mod, monster.extra_loot, "%s.extra_loot" % target_id, spec)
		_:
			_mod_error_fn.call(mod, "怪物 injection 不支持的 pool：%s" % pool_name)


func _inject_map_spawn(
		mod: ModInfo,
		map_data: MapData,
		pool_name: String,
		spec: Dictionary
) -> void:
	var monster_id := StringName(String(spec.get("monster_id", "")))
	if monster_id.is_empty() or _get_by_id_fn.call(
			ContentKindScript.Kind.MONSTER,
			monster_id
	) == null:
		_mod_error_fn.call(mod, "injection 找不到怪物：%s" % monster_id)
		return
	var entry := MapSpawnPoolEntry.new()
	entry.monster_id = monster_id
	entry.weight = float(spec.get("weight", 1.0))
	entry.level_range = _parse_level_range(spec.get("level_range", null), map_data.level_range)
	var problems: Array[String] = []
	entry.collect_problems(problems, map_data.level_range, "%s.%s" % [map_data.content_id, pool_name])
	if not problems.is_empty():
		for problem in problems:
			_mod_error_fn.call(mod, problem)
		return
	if pool_name == "mob_pool":
		map_data.mob_pool.append(entry)
	else:
		map_data.elite_pool.append(entry)


func _inject_monster_soul(mod: ModInfo, monster: MonsterData, spec: Dictionary) -> void:
	var soul_id := StringName(String(spec.get("soul_id", "")))
	var soul := _get_by_id_fn.call(ContentKindScript.Kind.SOUL, soul_id) as SoulData
	if soul == null:
		_mod_error_fn.call(mod, "injection 找不到魂灵：%s" % soul_id)
		return
	var drop_chance := float(spec.get("drop_chance", 0.2))
	if drop_chance < 0.0 or drop_chance > 1.0:
		_mod_error_fn.call(mod, "injection drop_chance 超出 0~1：%s" % drop_chance)
		return
	var entry := MonsterSoulEntry.new()
	entry.soul_id = soul_id
	entry.drop_chance = drop_chance
	monster.soul_entries.append(entry)


func _inject_loot_entry(mod: ModInfo, table: LootTable, label: String, spec: Dictionary) -> void:
	var item_id := StringName(String(spec.get("item_id", "")))
	var item := _resolve_item(item_id)
	if item == null:
		_mod_error_fn.call(mod, "%s injection 找不到物品：%s" % [label, item_id])
		return
	var chance := float(spec.get("chance", 0.2))
	var weight := float(spec.get("weight", 1.0))
	if chance < 0.0 or chance > 1.0 or weight < 0.0:
		_mod_error_fn.call(mod, "%s injection chance/weight 非法" % label)
		return
	var entry := LootEntry.new()
	entry.item = item
	entry.chance = chance
	entry.weight = weight
	entry.rarity_bonus = clampi(int(spec.get("rarity_bonus", 0)), 0, 4)
	var pool := _ensure_independent_pool(table)
	pool.entries.append(entry)


func _resolve_item(item_id: StringName) -> ItemData:
	if item_id.is_empty():
		return null
	for kind in [
			ContentKindScript.Kind.ITEM,
			ContentKindScript.Kind.SOUL,
			ContentKindScript.Kind.VESSEL,
	]:
		var res := _get_by_id_fn.call(kind, item_id) as ItemData
		if res != null:
			return res
	return null


func _ensure_map_loot(map_data: MapData, prop: StringName) -> LootTable:
	var table := map_data.get(prop) as LootTable
	if table == null:
		table = LootTable.new()
		map_data.set(prop, table)
	return table


func _ensure_independent_pool(table: LootTable) -> LootPool:
	for pool in table.pools:
		if pool != null and pool.mode == LootPool.Mode.INDEPENDENT:
			return pool
	var created := LootPool.new()
	created.mode = LootPool.Mode.INDEPENDENT
	table.pools.append(created)
	return created


func _parse_level_range(raw: Variant, fallback: Vector2i) -> Vector2i:
	if raw is Array and (raw as Array).size() >= 2:
		var arr := raw as Array
		return Vector2i(int(arr[0]), int(arr[1]))
	return fallback
