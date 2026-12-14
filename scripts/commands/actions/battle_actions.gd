extends RefCounted

const Battle: GDScript = preload("res://scripts/test_api/battle.gd")
const Args: GDScript = preload("res://scripts/commands/actions/action_args.gd")

const USAGE_START := "battle.start [map_id]"
const USAGE_SPAWN := "battle.spawn <monster_id> [count]"
const MAX_SPAWN_COUNT := 2000
const USAGE_DAMAGE := "battle.damage <target> <amount>"
const USAGE_HITBOX := "battle.hitbox [on|off]"
const USAGE_DMGNUM := "battle.dmgnum [on|off]"
const USAGE_WEATHER := "battle.weather [weather_id] [duration]"


static func start(args: PackedStringArray) -> Dictionary:
	var started := false
	if args.is_empty():
		started = Battle.start_battle()
	else:
		started = Battle.start_battle(StringName(args[0]))
	if not started:
		return CommandResult.fail("开战失败：找不到战斗窗口或地图")
	return CommandResult.ok(true)


static func stop(_args: PackedStringArray) -> Dictionary:
	Battle.stop_battle()
	return CommandResult.ok()


static func state(_args: PackedStringArray) -> Dictionary:
	return CommandResult.ok(Battle.get_battle_state())


static func spawn(args: PackedStringArray) -> Dictionary:
	var check: Dictionary = Args.require(args, 1, USAGE_SPAWN)
	if not check.ok:
		return check
	var count: int = 1
	if args.size() > 1:
		var parsed: Dictionary = Args.int_arg(args[1], USAGE_SPAWN)
		if not parsed.ok:
			return parsed
		count = int(parsed.value)
		if count < 1 or count > MAX_SPAWN_COUNT:
			return CommandResult.fail("数量必须是 1~%d\nusage: %s" % [MAX_SPAWN_COUNT, USAGE_SPAWN])
	var monster_id := StringName(args[0])
	var spawned: int = 0
	for _i in range(count):
		if not Battle.spawn_monster(monster_id):
			break
		spawned += 1
	if spawned == 0:
		return CommandResult.fail("刷怪失败：怪物不存在或战斗未运行")
	return CommandResult.ok({"monster_id": String(monster_id), "spawned": spawned})


static func damage(args: PackedStringArray) -> Dictionary:
	var check: Dictionary = Args.require(args, 2, USAGE_DAMAGE)
	if not check.ok:
		return check
	var amount: Dictionary = Args.float_arg(args[1], USAGE_DAMAGE)
	if not amount.ok:
		return amount
	if not Battle.damage_unit(args[0], float(amount.value)):
		return CommandResult.fail("伤害失败：目标不存在或数值无效")
	return CommandResult.ok(true)


static func hitbox(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		CombatTelemetry.show_colliders = not CombatTelemetry.show_colliders
	else:
		var raw := args[0].to_lower()
		if raw in ["on", "1", "true"]:
			CombatTelemetry.show_colliders = true
		elif raw in ["off", "0", "false"]:
			CombatTelemetry.show_colliders = false
		else:
			return CommandResult.fail("参数无效\nusage: %s" % USAGE_HITBOX)
	return CommandResult.ok({"show_colliders": CombatTelemetry.show_colliders})


static func dmgnum(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		CombatTelemetry.show_damage_numbers = not CombatTelemetry.show_damage_numbers
	else:
		var raw := args[0].to_lower()
		if raw in ["on", "1", "true"]:
			CombatTelemetry.show_damage_numbers = true
		elif raw in ["off", "0", "false"]:
			CombatTelemetry.show_damage_numbers = false
		else:
			return CommandResult.fail("参数无效\nusage: %s" % USAGE_DMGNUM)
	return CommandResult.ok({"show_damage_numbers": CombatTelemetry.show_damage_numbers})


static func weather(args: PackedStringArray) -> Dictionary:
	if args.is_empty():
		var cur_state: Dictionary = Battle.get_weather_state()
		if cur_state.is_empty():
			return CommandResult.fail("当前没有运行中的战斗")
		return CommandResult.ok(cur_state)
	var raw_id := args[0].strip_edges()
	if raw_id == "clear_override":
		if not Battle.clear_weather():
			return CommandResult.fail("清除临时天气失败：当前无临时天气或被阻止")
		return CommandResult.ok(Battle.get_weather_state())
	var duration: float = 0.0
	if args.size() > 1:
		var parsed: Dictionary = Args.float_arg(args[1], USAGE_WEATHER)
		if not parsed.ok:
			return parsed
		duration = maxf(float(parsed.value), 0.0)
	if not Battle.set_weather(StringName(raw_id), duration):
		return CommandResult.fail("切换天气失败：未知天气 %s 或战斗未运行\nusage: %s" % [raw_id, USAGE_WEATHER])
	return CommandResult.ok(Battle.get_weather_state())
