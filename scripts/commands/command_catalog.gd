extends RefCounted

const BATTLE: GDScript = preload("res://scripts/commands/actions/battle_actions.gd")
const INVENTORY: GDScript = preload("res://scripts/commands/actions/inventory_actions.gd")
const MAP: GDScript = preload("res://scripts/commands/actions/map_actions.gd")
const SAVE: GDScript = preload("res://scripts/commands/actions/save_actions.gd")
const CUBE: GDScript = preload("res://scripts/commands/actions/cube_actions.gd")
const DEBUG: GDScript = preload("res://scripts/commands/actions/debug_actions.gd")
const COMPLETERS: GDScript = preload("res://scripts/commands/command_completers.gd")

const BUILTIN_ENTRIES := {
	"help": {"usage": "help [command]", "summary": "列出命令或查看单条用法"},
	"clear": {"usage": "clear", "summary": "清空终端；AI 调用只返回 ok"},
	"echo": {"usage": "echo <text>", "summary": "原样回显；带空格的文本用引号"},
}

static var _entries: Dictionary = {}


static func entries() -> Dictionary:
	if _entries.is_empty():
		_entries = _build_entries()
	return _entries


static func builtin_entries() -> Dictionary:
	return BUILTIN_ENTRIES.duplicate(true)


static func all_entries() -> Dictionary:
	var result := builtin_entries()
	result.merge(entries(), true)
	return result


static func command_names() -> PackedStringArray:
	var names: Array = all_entries().keys()
	names.sort()
	return PackedStringArray(names)


static func get_entry(command: String) -> Dictionary:
	if BUILTIN_ENTRIES.has(command):
		return BUILTIN_ENTRIES[command]
	return entries().get(command, {})


static func _build_entries() -> Dictionary:
	return {
		"battle.start": {
			"usage": "battle.start [map_id]",
			"summary": "打开战斗窗口并开战；默认 forest_map",
			"handler": Callable(BATTLE, "start"),
			"complete": [Callable(COMPLETERS, "map_ids")],
		},
		"battle.stop": {
			"usage": "battle.stop",
			"summary": "结束当前战斗",
			"handler": Callable(BATTLE, "stop"),
		},
		"battle.state": {
			"usage": "battle.state",
			"summary": "当前战斗快照",
			"handler": Callable(BATTLE, "state"),
		},
		"battle.spawn": {
			"usage": "battle.spawn <monster_id> [count]",
			"summary": "立刻刷怪；count 省略为 1，上限 2000",
			"handler": Callable(BATTLE, "spawn"),
			"complete": [Callable(COMPLETERS, "monster_ids")],
		},
		"battle.damage": {
			"usage": "battle.damage <target> <amount>",
			"summary": "对目标造成伤害；target 为 player/enemy/单位名",
			"handler": Callable(BATTLE, "damage"),
			"complete": [Callable(COMPLETERS, "damage_targets")],
		},
		"battle.hitbox": {
			"usage": "battle.hitbox [on|off]",
			"summary": "开关战斗碰撞体显示（也可按 F3）",
			"handler": Callable(BATTLE, "hitbox"),
		},
		"battle.dmgnum": {
			"usage": "battle.dmgnum [on|off]",
			"summary": "开关战斗伤害数字显示",
			"handler": Callable(BATTLE, "dmgnum"),
		},
		"battle.weather": {
			"usage": "battle.weather [weather_id] [duration]",
			"summary": "查看或切换当前战斗天气（weather_id 传 clear_override 可退回基础天气）",
			"handler": Callable(BATTLE, "weather"),
			"complete": [Callable(COMPLETERS, "weather_ids")],
		},
		"soul.list": {
			"usage": "soul.list",
			"summary": "列出所有魂灵 content_id",
			"handler": Callable(INVENTORY, "soul_list"),
		},
		"soul.add": {
			"usage": "soul.add <soul_id> [container]",
			"summary": "把魂灵放进容器；container 为空时从仓库第 1 页找空位",
			"handler": Callable(INVENTORY, "soul_add"),
			"complete": [
				Callable(COMPLETERS, "soul_ids"),
				Callable(COMPLETERS, "container_names"),
			],
		},
		"soul.roll": {
			"usage": "soul.roll <soul_id> [rarity]",
			"summary": "按稀有度生成一颗带情绪构成的魂灵并放入仓库；rarity 默认 3",
			"handler": Callable(INVENTORY, "soul_roll"),
			"complete": [Callable(COMPLETERS, "soul_ids")],
		},
		"vessel.list": {
			"usage": "vessel.list",
			"summary": "列出所有魂器 content_id",
			"handler": Callable(INVENTORY, "vessel_list"),
		},
		"vessel.add": {
			"usage": "vessel.add <vessel_id> [container]",
			"summary": "把魂器放进容器；container 为空时从仓库第 1 页找空位",
			"handler": Callable(INVENTORY, "vessel_add"),
			"complete": [
				Callable(COMPLETERS, "vessel_ids"),
				Callable(COMPLETERS, "container_names"),
			],
		},
		"vessel.equip": {
			"usage": "vessel.equip <vessel_id>",
			"summary": "把魂器直接装进角色魂器网格",
			"handler": Callable(INVENTORY, "vessel_equip"),
			"complete": [Callable(COMPLETERS, "vessel_ids")],
		},
		"map.list": {
			"usage": "map.list",
			"summary": "列出地图 id",
			"handler": Callable(MAP, "list"),
		},
		"map.add": {
			"usage": "map.add [map_id] [slot]",
			"summary": "把地图放到地图板；slot 省略时用第一个空槽",
			"handler": Callable(MAP, "add"),
			"complete": [
				Callable(COMPLETERS, "map_ids"),
				Callable(COMPLETERS, "map_slots"),
			],
		},
		"map.state": {
			"usage": "map.state",
			"summary": "地图板 8 个槽位和中心待放地图",
			"handler": Callable(MAP, "state"),
		},
		"map.start": {
			"usage": "map.start <slot>",
			"summary": "从地图板指定槽位开战",
			"handler": Callable(MAP, "start"),
			"complete": [Callable(COMPLETERS, "map_slots")],
		},
		"collection.unlock": {
			"usage": "collection.unlock",
			"summary": "永久解锁全部见闻（怪物/魂灵/魂器）",
			"handler": Callable(INVENTORY, "collection_unlock"),
		},
		"map.unlock_stones": {
			"usage": "map.unlock_stones",
			"summary": "解锁全部地图修饰石",
			"handler": Callable(MAP, "unlock_stones"),
		},
		"save.new": {
			"usage": "save.new [character_id]",
			"summary": "新游戏并占第一个空槽；默认小修女",
			"handler": Callable(SAVE, "new_game"),
			"complete": [Callable(COMPLETERS, "character_ids")],
		},
		"save.load": {
			"usage": "save.load <slot>",
			"summary": "走完整流程读取存档",
			"handler": Callable(SAVE, "load"),
			"complete": [Callable(COMPLETERS, "save_slots")],
		},
		"save.now": {
			"usage": "save.now",
			"summary": "立即保存当前活动槽",
			"handler": Callable(SAVE, "now"),
		},
		"cube.state": {
			"usage": "cube.state",
			"summary": "立方体朝向、缩放和层级快照",
			"handler": Callable(CUBE, "state"),
		},
		"debug.state": {
			"usage": "debug.state",
			"summary": "当前战斗调试快照",
			"handler": Callable(DEBUG, "state"),
		},
	}
