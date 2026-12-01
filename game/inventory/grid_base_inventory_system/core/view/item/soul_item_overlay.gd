class_name SoulItemOverlay
extends RefCounted

const SCANLINE_SHADER := preload("res://assets/shaders/soul_scanline.gdshader")
const HASTE_BADGE_SCENE := preload("res://game/content/kits/jiasu.tscn")
const SLOW_BADGE_SCENE := preload("res://game/content/kits/jiansu.tscn")
const FREEZE_BADGE_SCENE := preload("res://game/content/kits/bingdong.tscn")
const STATUS_BADGE_SIZE := Vector2(16.0, 10.0)
const BADGE_TOP: int = 0
const BADGE_CENTER: int = 1
const BADGE_BOTTOM: int = 2

var _host: Control
var _soul: SoulData
var _runtime: SoulRuntime
var _haste_badge: Control
var _slow_badge: Control
var _freeze_badge: Control


func _init(host: Control, soul: SoulData) -> void:
	_host = host
	_soul = soul
	_ensure_scanline_material()


func attach() -> void:
	if _soul == null:
		return
	if not SoulRuntimeDB.runtime_registered.is_connected(_on_runtime_registered):
		SoulRuntimeDB.runtime_registered.connect(_on_runtime_registered)
	if not SoulRuntimeDB.runtime_unregistered.is_connected(_on_runtime_unregistered):
		SoulRuntimeDB.runtime_unregistered.connect(_on_runtime_unregistered)
	_bind_runtime(SoulRuntimeDB.get_runtime(_soul))


func detach() -> void:
	if SoulRuntimeDB != null:
		if SoulRuntimeDB.runtime_registered.is_connected(_on_runtime_registered):
			SoulRuntimeDB.runtime_registered.disconnect(_on_runtime_registered)
		if SoulRuntimeDB.runtime_unregistered.is_connected(_on_runtime_unregistered):
			SoulRuntimeDB.runtime_unregistered.disconnect(_on_runtime_unregistered)
	_bind_runtime(null)


func sync_visuals() -> void:
	_apply_shader_state()
	_refresh_status_badges()


func overrides_shader_param(param_name: String) -> bool:
	return param_name == "enable" or param_name == "progress" or param_name == "freeze"


func _ensure_scanline_material() -> void:
	if _host == null:
		return
	if not (_host.material is ShaderMaterial):
		var mat := ShaderMaterial.new()
		mat.shader = SCANLINE_SHADER
		_host.material = mat
	var shader_mat := _host.material as ShaderMaterial
	shader_mat.set_shader_parameter("line_color", GameColors.to_color(GameColors.SOUL_LINE))
	shader_mat.set_shader_parameter("freeze_color", GameColors.to_color(GameColors.SOUL_FREEZE))
	shader_mat.set_shader_parameter("enable", 0.0)
	shader_mat.set_shader_parameter("progress", 0.0)
	shader_mat.set_shader_parameter("freeze", 0.0)


func _on_runtime_registered(runtime: SoulRuntime) -> void:
	if runtime != null and runtime.soul == _soul:
		_bind_runtime(runtime)


func _on_runtime_unregistered(runtime: SoulRuntime) -> void:
	if _runtime == runtime:
		_bind_runtime(null)


func _bind_runtime(runtime: SoulRuntime) -> void:
	if _runtime == runtime:
		_apply_shader_state()
		return
	if _runtime != null and _runtime.changed.is_connected(_on_runtime_changed):
		_runtime.changed.disconnect(_on_runtime_changed)
	_runtime = runtime
	if _runtime != null:
		_ensure_status_badges()
		_runtime.changed.connect(_on_runtime_changed)
	sync_visuals()


func _on_runtime_changed() -> void:
	sync_visuals()


func _apply_shader_state() -> void:
	if _host == null or not (_host.material is ShaderMaterial):
		return
	var shader_mat := _host.material as ShaderMaterial
	var active_scanline := _runtime != null and _runtime.ability != null
	shader_mat.set_shader_parameter("enable", 1.0 if active_scanline else 0.0)
	shader_mat.set_shader_parameter("progress", _runtime.scanline_progress if active_scanline else 0.0)
	var frozen := _runtime != null and _runtime.freeze_seconds > 0.0
	shader_mat.set_shader_parameter("freeze", 1.0 if frozen else 0.0)


func _ensure_status_badges() -> void:
	if _host == null:
		return
	if _haste_badge == null:
		_haste_badge = _make_status_badge(HASTE_BADGE_SCENE, "HasteBadge")
	if _slow_badge == null:
		_slow_badge = _make_status_badge(SLOW_BADGE_SCENE, "SlowBadge")
	if _freeze_badge == null:
		_freeze_badge = _make_status_badge(FREEZE_BADGE_SCENE, "FreezeBadge")


func _make_status_badge(scene: PackedScene, badge_name: String) -> Control:
	var badge := scene.instantiate() as Control
	badge.name = badge_name
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in badge.get_children():
		if child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host.add_child(badge)
	badge.set_anchors_preset(Control.PRESET_TOP_LEFT)
	badge.size = STATUS_BADGE_SIZE
	badge.position = Vector2.ZERO
	badge.visible = false
	return badge


func _refresh_status_badges() -> void:
	if _host == null:
		return
	var haste := _runtime.haste_seconds if _runtime != null else 0.0
	var freeze := _runtime.freeze_seconds if _runtime != null else 0.0
	var slow := _runtime.slow_seconds if _runtime != null else 0.0
	_update_status_badge(_haste_badge, haste, BADGE_TOP)
	_update_status_badge(_freeze_badge, freeze, BADGE_CENTER)
	_update_status_badge(_slow_badge, slow, BADGE_BOTTOM)


func _update_status_badge(badge: Control, seconds: float, position_mode: int) -> void:
	if badge == null:
		return
	badge.visible = seconds > 0.0
	var host_size := _host.size
	var x := roundf((host_size.x - STATUS_BADGE_SIZE.x) * 0.5)
	var y := 0.0
	match position_mode:
		BADGE_TOP:
			y = 0.0
		BADGE_CENTER:
			y = roundf((host_size.y - STATUS_BADGE_SIZE.y) * 0.5)
		BADGE_BOTTOM:
			y = roundf(host_size.y - STATUS_BADGE_SIZE.y)
	badge.position = Vector2(x, y)
	if not badge.visible:
		return
	var label := badge.get_node_or_null("Label") as Label
	if label != null:
		label.text = "%.1f" % seconds
