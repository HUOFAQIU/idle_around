@tool
class_name BattleCuePresets
extends RefCounted

const FX_BURN := Color(2.4, 0.85, 0.22, 0.95)
const FX_HEAL := Color(0.45, 2.2, 0.85, 0.90)
const CORE_CUE_PATHS: Dictionary = {
	"Cue.Combat.ClawSlash": "res://base_mods/core/cues/claw_slash.tres",
	"Cue.Combat.AxeSlash": "res://base_mods/core/cues/axe_slash.tres",
	"Cue.Combat.WolfSlash": "res://base_mods/core/cues/wolf_slash.tres",
	"Cue.Combat.FangBite": "res://base_mods/core/cues/fang_bite.tres",
	"Cue.Combat.VenomBite": "res://base_mods/core/cues/venom_bite.tres",
	"Cue.Combat.WoodStrike": "res://base_mods/core/cues/wood_strike.tres",
	"Cue.Combat.ArrowHit": "res://base_mods/core/cues/arrow_hit.tres",
	"Cue.Combat.TridentThrust": "res://base_mods/core/cues/trident_thrust.tres",
	"Cue.Combat.Snare": "res://base_mods/core/cues/snare.tres",
	"Cue.Combat.GroundSlam": "res://base_mods/core/cues/ground_slam.tres",
	"Cue.Combat.Lightning": "res://base_mods/core/cues/lightning.tres",
	"Cue.Combat.PoisonApply": "res://base_mods/core/cues/poison_apply.tres",
	"Cue.Status.Burn": "res://base_mods/core/cues/status_burn.tres",
	"Cue.Status.Poison": "res://base_mods/core/cues/status_poison.tres",
	"Cue.Status.Freeze": "res://base_mods/core/cues/status_freeze.tres",
	"Cue.Status.Shield": "res://base_mods/core/cues/status_shield.tres",
	"Cue.Status.Heal": "res://base_mods/core/cues/status_heal.tres",
}

static var _cache_ready: bool = false
static var _cache: Dictionary = {}


static func get_def(tag: String) -> BattleCueDef:
	_ensure_loaded()
	return _cache.get(tag, null) as BattleCueDef


static func hit_cue_options() -> Array[Dictionary]:
	_ensure_loaded()
	var result: Array[Dictionary] = [{"tag": &"", "label": "无特效"}]
	for key in _cache.keys():
		var tag_str := String(key)
		var cue_def := _cache[key] as BattleCueDef
		if cue_def == null:
			continue
		var lbl := cue_def.display_name if not cue_def.display_name.is_empty() else tag_str
		result.append({
			"tag": StringName(tag_str),
			"label": "%s (%s)" % [lbl, tag_str],
		})
	return result


static func reload() -> void:
	_cache_ready = false
	_cache.clear()
	_ensure_loaded()


static func _ensure_loaded() -> void:
	if _cache_ready:
		return
	_cache_ready = true
	if not Engine.is_editor_hint() and ContentDB != null:
		for entry in ContentDB.get_cue_entries():
			var cue_def := entry.resource as BattleCueDef
			if cue_def != null:
				_cache[String(entry.content_id)] = cue_def
		if not _cache.is_empty():
			return
	for tag in CORE_CUE_PATHS.keys():
		var full_path := String(CORE_CUE_PATHS[tag])
		var res := ResourceLoader.load(full_path) as BattleCueDef
		if res != null:
			_cache[String(tag)] = res
