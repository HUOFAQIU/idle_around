extends RefCounted

const ContainerIdsScript = preload("res://scripts/state/container_ids.gd")


static func get_emotion_ids() -> Array[StringName]:
	return SoulEmotion.IDS.duplicate()


static func get_emotion_ranges(soul_id: StringName) -> Dictionary:
	var soul := ContentDB.get_soul(soul_id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % soul_id)
		return {}
	var result := {}
	for id in SoulEmotion.ordered_ids(soul.emotion_ranges):
		var bounds: Variant = SoulEmotion.dict_get(soul.emotion_ranges, id, null)
		if bounds is Vector2:
			result[String(id)] = [(bounds as Vector2).x, (bounds as Vector2).y]
	return result


static func get_effective_emotion_ids(soul_id: StringName) -> Array[StringName]:
	var soul := ContentDB.get_soul(soul_id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % soul_id)
		return []
	return SoulEmotion.effective_ids(soul.emotion_ranges)


static func roll_soul_emotions(
		soul_id: StringName,
		rarity: int = SoulEmotion.DEFAULT_RARITY,
		rng_seed: int = 0
) -> Dictionary:
	var soul := ContentDB.get_soul(soul_id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % soul_id)
		return {}
	var instance := soul.make_instance() as SoulData
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	SoulEmotionRoller.roll(instance, rarity, rng)
	return _snapshot(instance)


static func roll_loot_soul_emotions(
		soul_id: StringName,
		rarity: int = SoulEmotion.DEFAULT_RARITY,
		rng_seed: int = 0
) -> Dictionary:
	var soul := ContentDB.get_soul(soul_id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % soul_id)
		return {}
	var entry := DropEntry.new()
	entry.item = soul
	entry.chance = 1.0
	var unit := BattleUnit.new()
	unit.drops.append(entry)
	var delivered: Array[ItemData] = []
	var deliver := func(item: ItemData) -> bool:
		delivered.append(item)
		return true
	var roller := LootRoller.new(BattleEventBus.new(), deliver)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	roller.roll(unit, rng, rarity)
	unit.free()
	if delivered.is_empty():
		return {}
	return _snapshot(delivered[0] as SoulData)


static func roll_soul_to_warehouse(
		soul_id: StringName,
		rarity: int = SoulEmotion.DEFAULT_RARITY,
		rng_seed: int = -1
) -> Dictionary:
	var soul := ContentDB.get_soul(soul_id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % soul_id)
		return {}
	var instance := soul.make_instance() as SoulData
	var rng := RandomNumberGenerator.new()
	if rng_seed >= 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	SoulEmotionRoller.roll(instance, clampi(rarity, 1, 5), rng)
	if not Warehouse.add_item_instance(instance):
		return {}
	return _snapshot(instance)


static func apply_soul_emotions(soul_id: StringName, emotions: Dictionary) -> Dictionary:
	var soul := ContentDB.get_soul(soul_id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % soul_id)
		return {}
	var instance := soul.make_instance() as SoulData
	instance.emotions = _normalize(emotions)
	return _snapshot(instance)


static func get_soul_tooltip_text_with_emotions(
		soul_id: StringName, emotions: Dictionary
) -> String:
	var soul := ContentDB.get_soul(soul_id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % soul_id)
		return ""
	var instance := soul.make_instance() as SoulData
	instance.emotions = _normalize(emotions)
	return "%s\n%s" % [instance.item_name, SoulTooltip.build(instance, TooltipText.Format.PLAIN)]


static func check_soul_emotion_roundtrip(
		soul_id: StringName,
		rarity: int = SoulEmotion.DEFAULT_RARITY,
		rng_seed: int = 0
) -> Dictionary:
	var rolled := roll_soul_emotions(soul_id, rarity, rng_seed)
	var soul := ContentDB.get_soul(soul_id)
	if soul == null or rolled.is_empty():
		return {"ok": false, "checks": []}
	var instance := soul.make_instance() as SoulData
	instance.emotions = _normalize(rolled.get("emotions", {}))
	var record := SaveCodec.encode_item(instance)
	var restored := SaveCodec.decode_item(record) as SoulData
	var checks: Array[Dictionary] = []
	var before := _snapshot(instance)
	var after := _snapshot(restored)
	_check(
			checks,
			"情绪随存档往返",
			before["emotions"] == after["emotions"] and before["values"] == after["values"],
			{"before": before["emotions"], "after": after["emotions"]}
	)
	var passed := true
	for check in checks:
		if not bool(check["passed"]):
			passed = false
	return {"ok": passed, "checks": checks}


static func _snapshot(soul: SoulData) -> Dictionary:
	var emotions := {}
	for id in SoulEmotion.ordered_ids(soul.emotions):
		emotions[String(id)] = SoulEmotionValues.share(soul, id)
	var values := {}
	for id in SoulEmotion.ordered_ids(soul.emotion_ranges):
		if SoulEmotion.dict_get(soul.emotions, id, null) == null:
			continue
		values[String(id)] = SoulEmotionValues.value(soul, id)
	return {
		"emotions": emotions,
		"values": values,
		"damage": SoulEmotionValues.damage_base(soul),
		"cooldown": SoulEmotionValues.cooldown_seconds(soul),
		"cast_times": SoulEmotionValues.cast_times(soul),
	}


static func _normalize(emotions: Dictionary) -> Dictionary:
	var result := {}
	for key in emotions:
		var id := StringName(String(key))
		if not SoulEmotion.is_valid(id):
			continue
		var value := clampi(int(emotions[key]), 0, 100)
		if value > 0:
			result[id] = value
	return result


static func _check(
		checks: Array[Dictionary],
		name: String,
		passed: bool,
		detail: Variant = ""
) -> void:
	checks.append({"name": name, "passed": passed, "detail": detail})


static func get_soul_ids() -> Array[StringName]:
	return ContentDB.get_soul_ids()


static func get_soul_types(id: StringName) -> Array[StringName]:
	var soul := ContentDB.get_soul(id)
	if soul == null:
		return []
	return soul.types.duplicate()


static func get_soul_tags(id: StringName) -> Array[StringName]:
	var soul := ContentDB.get_soul(id)
	if soul == null:
		return []
	return soul.tags.duplicate()


static func get_soul_size_tag(id: StringName) -> StringName:
	var soul := ContentDB.get_soul(id)
	return soul.size_tag() if soul != null else &""


static func get_skill_tags() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in ContentDB.get_soul_ids():
		var soul := ContentDB.get_soul(id)
		if soul == null or (not soul.is_active_soul() and soul.event_hooks().is_empty()):
			continue
		result.append({
			"content_id": String(id),
			"ability_tag": "Skill." + String(id),
		})
	return result


static func get_soul_card_info(id: StringName) -> Dictionary:
	var soul := ContentDB.get_soul(id)
	if soul == null:
		push_warning("TestAPI：魂灵不存在 %s" % id)
		return {}
	return {
		"icon": soul.icon.resource_path if soul.icon != null else "",
		"columns": soul.columns,
		"rows": soul.rows,
		"label": soul.item_name,
	}


static func get_soul_damage_scaling(id: StringName) -> Dictionary:
	var soul := ContentDB.get_soul(id)
	if soul == null:
		return {}
	var preview := SoulPreview.base_for(soul)
	return {
		"base_damage": preview.value(SoulAttrKeys.DAMAGE, 0.0),
		"bonus_per_matching_soul": float(preview.vars.get(&"damage_per_soul", 0.0)),
	}


static func get_equipped_soul_damage_preview(id: StringName) -> Dictionary:
	var context := equipped_soul_context(id)
	if context.is_empty():
		return {}
	var preview := context["preview"] as SoulPreview
	return {
		"base_damage": preview.attributes.get_base(SoulAttrKeys.DAMAGE, 0.0),
		"bonus_per_matching_soul": float(preview.vars.get(&"damage_per_soul", 0.0)),
		"player_damage_bonus": preview.unit_damage_bonus,
		"is_dynamic": preview.is_dynamic,
		"total": preview.total_damage(),
	}


static func get_soul_steps(id: StringName) -> Array[Dictionary]:
	var soul := ContentDB.get_soul(id)
	if soul == null:
		return []
	var result: Array[Dictionary] = []
	if soul.is_active_soul():
		result.append({
			"index": 0,
			"name": soul.item_name,
			"triggers": [SoulEvents.SELF_USED],
		})
	var hooks := soul.event_hooks()
	for index in hooks.size():
		var hook: Variant = hooks[index]
		if not (hook is Dictionary):
			continue
		var dict := hook as Dictionary
		result.append({
			"index": result.size(),
			"name": String(dict.get("name", "")),
			"triggers": dict.get("events", []),
		})
	return result


static func get_soul_cast_times(id: StringName) -> int:
	var soul := ContentDB.get_soul(id)
	if soul == null:
		return 0
	return maxi(SoulPreview.base_for(soul).attributes.get_int(SoulAttrKeys.MULTICAST, 1), 1)


static func equipped_soul_context(id: StringName) -> Dictionary:
	var runtime := _player_runtime_for(id)
	if runtime != null and runtime.soul != null:
		return {
			"soul": runtime.soul,
			"preview": SoulPreview.for_runtime(runtime),
		}
	var entry := _equipped_soul_entry(id)
	if entry.is_empty():
		return {}
	var soul := entry["soul"] as SoulData
	var grid := ContainerRepository.instance.get_container(ContainerIdsScript.VESSEL_GRID)
	return {
		"soul": soul,
		"preview": SoulPreview.for_vessels(
				soul, SoulVesselData.combat_vessels_in(grid)
		),
	}


static func _player_runtime_for(id: StringName) -> SoulRuntime:
	for runtime in SoulRuntimeDB.player_runtimes():
		if runtime.soul != null and runtime.soul.content_id == id:
			return runtime
	return null


static func _equipped_soul_entry(id: StringName) -> Dictionary:
	var grid := ContainerRepository.instance.get_container(ContainerIdsScript.VESSEL_GRID)
	if grid == null:
		return {}
	for vessel in SoulVesselData.combat_vessels_in(grid):
		for item in vessel.ensure_contents().items:
			if item is SoulData and (item as SoulData).content_id == id:
				return {"soul": item as SoulData, "vessel": vessel}
	return {}
