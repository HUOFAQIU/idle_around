class_name TerminalIcons
extends RefCounted

const TREE_BRANCH: String = "├── "
const TREE_LAST: String = "└── "
const TREE_PIPE: String = "│   "
const TREE_SPACE: String = "    "
const BAR_FULL: String = "█"
const BAR_EMPTY: String = "░"
const SPARK_BLOCKS: String = "▁▂▃▄▅▆▇█"
const SPINNER_FRAMES: Array[String] = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"]

const BOX_TL: String = "╭"
const BOX_TR: String = "╮"
const BOX_BL: String = "╰"
const BOX_BR: String = "╯"
const BOX_H: String = "─"
const BOX_V: String = "│"

const _TABLE: Dictionary[String, Array] = {
	"powerline": ["\uE0B0", ""],
	"powerline_left": ["\uE0B2", ""],
	"pill_right": ["\uE0B4", ""],
	"pill_left": ["\uE0B6", ""],
	"prompt": ["❯", ">"],
	"ok": ["\uF00C", "✓"],
	"err": ["\uF00D", "✗"],
	"warn": ["\uF071", "!"],
	"dot": ["●", "•"],
	"terminal": ["\uF120", ">_"],
	"slot": ["\uF0C7", "◈"],
	"mod": ["\uF12E", "◆"],
	"clock": ["\uF017", "◷"],
	"folder": ["\uF07B", "▸"],
	"file": ["\uF15B", "▪"],
	"soul": ["\uF06D", "✦"],
	"monster": ["\uF188", "❖"],
	"vessel": ["\uF0B1", "▣"],
	"map": ["\uF279", "▤"],
	"stone": ["\uF219", "◇"],
	"item": ["\uF466", "▫"],
	"shield": ["\uF132", "⛨"],
	"bolt": ["\uF0E7", "⚡"],
	"heart": ["\uF004", "♥"],
	"gear": ["\uF013", "⚙"],
	"search": ["\uF002", "?"],
	"copy": ["\uF0C5", "⎘"],
}


static func get_icon(key: String, use_nerd: bool = false) -> String:
	var pair: Array = _TABLE.get(key, [])
	if pair.size() < 2:
		return ""
	return String(pair[0] if use_nerd else pair[1])
