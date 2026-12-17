extends RefCounted

const InventoryApi: GDScript = preload("res://scripts/test_api/inventory.gd")
const Soul: GDScript = preload("res://scripts/test_api/soul.gd")
const Collection: GDScript = preload("res://scripts/test_api/collection.gd")
const Args: GDScript = preload("res://scripts/commands/actions/action_args.gd")

const USAGE_ADD := "soul.add <soul_id> [container]"
const USAGE_ROLL := "soul.roll <soul_id> [rarity]"
const USAGE_VESSEL_ADD := "vessel.add <vessel_id> [container]"
const USAGE_VESSEL_EQUIP := "vessel.equip <vessel_id>"


static func soul_list(_args: PackedStringArray) -> Dictionary:
	return CommandResult.ok(Soul.get_soul_ids())


static func soul_add(args: PackedStringArray) -> Dictionary:
	var check: Dictionary = Args.require(args, 1, USAGE_ADD)
	if not check.ok:
		return check
	var container := args[1] if args.size() > 1 else ""
	if not container.is_empty() and not InventoryApi.has_container(container):
		return CommandResult.fail("容器不存在：%s" % container)
	if not InventoryApi.add_soul(StringName(args[0]), container):
		return CommandResult.fail("放入失败：魂灵不存在或容器放不下")
	return CommandResult.ok(true)


static func soul_roll(args: PackedStringArray) -> Dictionary:
	var check: Dictionary = Args.require(args, 1, USAGE_ROLL)
	if not check.ok:
		return check
	var rarity := SoulEmotion.DEFAULT_RARITY
	if args.size() > 1:
		var parsed: Dictionary = Args.int_arg(args[1], USAGE_ROLL)
		if not parsed.ok:
			return parsed
		rarity = int(parsed.value)
		if rarity < 1 or rarity > 5:
			return CommandResult.fail("稀有度必须是 1~5\nusage: %s" % USAGE_ROLL)
	var result: Dictionary = Soul.roll_soul_to_warehouse(StringName(args[0]), rarity)
	if result.is_empty():
		return CommandResult.fail("放入失败：魂灵不存在或仓库放不下")
	return CommandResult.ok(result)


static func vessel_list(_args: PackedStringArray) -> Dictionary:
	return CommandResult.ok(InventoryApi.get_vessel_ids())


static func vessel_add(args: PackedStringArray) -> Dictionary:
	var check: Dictionary = Args.require(args, 1, USAGE_VESSEL_ADD)
	if not check.ok:
		return check
	var container := args[1] if args.size() > 1 else ""
	if not container.is_empty() and not InventoryApi.has_container(container):
		return CommandResult.fail("容器不存在：%s" % container)
	if not InventoryApi.add_vessel(StringName(args[0]), container):
		return CommandResult.fail("放入失败：魂器不存在或容器放不下")
	return CommandResult.ok(true)


static func vessel_equip(args: PackedStringArray) -> Dictionary:
	var check: Dictionary = Args.require(args, 1, USAGE_VESSEL_EQUIP)
	if not check.ok:
		return check
	if not InventoryApi.equip_vessel(StringName(args[0])):
		return CommandResult.fail("装备失败：魂器不存在或魂器网格放不下")
	return CommandResult.ok(true)


static func collection_unlock(_args: PackedStringArray) -> Dictionary:
	return CommandResult.ok(Collection.unlock_all_collection())
