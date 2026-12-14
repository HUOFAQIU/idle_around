class_name GameColors
extends RefCounted

const DAMAGE := Color("#f5503d")
const CRIT := Color("#c44031")
const BURN := Color("#ff9f45")
const POISON := Color("#0ebe4f")
const HASTE := Color("#00ecc3")
const SLOW := Color("#cb9f6e")
const CHARGE := HASTE
const HEAL := Color("#8eea31")
const REGEN := HEAL
const FREEZE := Color("#3fc8f7")
const SHIELD := Color("#f4cf20")

const STATUS := {
	"伤害": DAMAGE,
	"灼烧": BURN,
	"剧毒": POISON,
	"加速": HASTE,
	"减速": SLOW,
	"充能": CHARGE,
	"生命再生": REGEN,
	"治疗": HEAL,
	"暴击": CRIT,
	"暴击率": CRIT,
	"冻结": FREEZE,
	"迅捷": HASTE,
	"迟缓": SLOW,
	"护盾": SHIELD,
}
const STATUS_PATTERN : String = "生命再生|暴击率|灼烧|剧毒|治疗|护盾|冻结|迅捷|迟缓|加速|减速|充能|伤害|暴击"


static func status_color(display_name: String) -> Color:
	return STATUS.get(display_name, Color.WHITE)
