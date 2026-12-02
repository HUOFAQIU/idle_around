class_name TerminalIcons
extends RefCounted

const TREE_BRANCH: String = "├── "
const TREE_LAST: String = "└── "
const TREE_PIPE: String = "│   "
const TREE_SPACE: String = "    "
const BAR_FULL: String = "█"
const BAR_EMPTY: String = "░"

const _TABLE: Dictionary[String, Array] = {
	"powerline": ["\uE0B0", ""],
	"prompt": ["❯", ">"],
	"ok": ["\uF00C", "✓"],
	"err": ["\uF00D", "✗"],
	"warn": ["\uF071", "!"],
	"dot": ["●", "•"],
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
}


static func get_icon(key: String, use_nerd: bool = false) -> String:
	var pair: Array = _TABLE.get(key, [])
	if pair.size() < 2:
		return ""
	return String(pair[0] if use_nerd else pair[1])
