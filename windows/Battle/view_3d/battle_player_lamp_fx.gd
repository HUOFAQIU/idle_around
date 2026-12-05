class_name BattlePlayerLampFx
extends RefCounted

const PIXEL_RIG := preload("res://windows/Battle/view_3d/pixel_viewport_rig.gd")

const LAMP_LIGHT_COLOR := Color(1.0, 0.72, 0.30, 1.0)
const LAMP_HALO_COLOR := Vector3(1.0, 0.68, 0.24)
const LAMP_SCATTER_COLOR := Vector3(1.6, 0.90, 0.32)
const LAMP_LIGHT_BASE_ENERGY: float = 2.2
const LAMP_LIGHT_RANGE: float = 7.5
const LAMP_HALO_SIZE: float = 1.45
const LAMP_FLAME_SIZE := Vector2(0.58, 0.76)
const LAMP_FLAME_COLOR := Vector3(1.0, 0.62, 0.24)

var _light: OmniLight3D
var _halo: MeshInstance3D
var _halo_mat: ShaderMaterial
var _flame: MeshInstance3D
var _flame_mat: ShaderMaterial

var _flame_active: bool = false
var _light_active: bool = false
var _world_pos := Vector3.ZERO
var _time: float = 0.0
var _pulse_energy: float = 0.0
var _pulse_tint := LAMP_LIGHT_COLOR
var _pos_arr := PackedVector3Array([Vector3.ZERO])
var _col_arr := PackedVector3Array([LAMP_SCATTER_COLOR])
var _last_light_count: int = -1

func setup(world: Node3D) -> void:
	_light = OmniLight3D.new()
	_light.name = "PlayerCoalLampLight"
	_light.light_color = LAMP_LIGHT_COLOR
	_light.light_energy = LAMP_LIGHT_BASE_ENERGY
	_light.omni_range = LAMP_LIGHT_RANGE
	_light.omni_attenuation = 1.35
	_light.shadow_enabled = false
	_light.visible = false
	world.add_child(_light)

	var flame_sh := load("res://windows/Battle/shaders/flame.gdshader") as Shader
	if flame_sh == null:
		return

	var qm := QuadMesh.new()
	qm.size = Vector2(LAMP_HALO_SIZE, LAMP_HALO_SIZE)
	_halo_mat = ShaderMaterial.new()
	_halo_mat.shader = flame_sh
	_halo_mat.set_shader_parameter("u_is_halo", 1.0)
	_halo_mat.set_shader_parameter("u_col", LAMP_HALO_COLOR)
	_halo_mat.set_shader_parameter("u_intensity", 0.55)
	_halo = MeshInstance3D.new()
	_halo.name = "PlayerCoalLampHalo"
	_halo.mesh = qm
	_halo.material_override = _halo_mat
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.visible = false
	world.add_child(_halo)

	var fm := QuadMesh.new()
	fm.size = LAMP_FLAME_SIZE
	_flame_mat = ShaderMaterial.new()
	_flame_mat.shader = flame_sh
	_flame_mat.set_shader_parameter("u_is_halo", 0.0)
	_flame_mat.set_shader_parameter("u_seed", 1.7)
	_flame_mat.set_shader_parameter("u_col", LAMP_FLAME_COLOR)
	_flame_mat.set_shader_parameter("u_intensity", 0.92)
	_flame = MeshInstance3D.new()
	_flame.name = "PlayerCoalLampFlame"
	_flame.mesh = fm
	_flame.material_override = _flame_mat
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.visible = false
	world.add_child(_flame)

func set_state(world_pos: Vector3, flame_active: bool, light_active: bool) -> void:
	_world_pos = world_pos
	_flame_active = flame_active
	_light_active = light_active


func trigger_pulse(tint: Color, strength: float = 0.45) -> void:
	_pulse_energy = minf(0.55, maxf(_pulse_energy, clampf(strength, 0.15, 0.55)))
	var peak := maxf(maxf(tint.r, maxf(tint.g, tint.b)), 1.0)
	_pulse_tint = Color.BLACK.lerp(tint, 1.0 / peak)
	_pulse_tint.a = 1.0


func update(rdt: float, paused: bool, mist_mat: ShaderMaterial, weather_ctrl: BattleWeatherController) -> void:
	if not paused and (_flame_active or _light_active):
		_time += rdt
		if _pulse_energy > 0.0:
			_pulse_energy = maxf(0.0, _pulse_energy - rdt * 2.5)
	var flick := 1.0 + 0.08 * sin(_time * 7.3) + 0.05 * sin(_time * 13.7)
	var pulse_boost := 1.0 + _pulse_energy * 0.90
	var tint_w := clampf(_pulse_energy * 0.75, 0.0, 0.48)
	var tint_v := Vector3(_pulse_tint.r, _pulse_tint.g, _pulse_tint.b)
	var flame_col := LAMP_FLAME_COLOR.lerp(tint_v, tint_w)
	var halo_col := LAMP_HALO_COLOR.lerp(tint_v, tint_w)
	var light_col := LAMP_LIGHT_COLOR.lerp(_pulse_tint, tint_w)
	var scatter_col := LAMP_SCATTER_COLOR.lerp(tint_v * 1.6, tint_w)
	var toward_cam := Vector3(
		sin(PIXEL_RIG.CAM_YAW) * cos(PIXEL_RIG.CAM_ELEV),
		sin(PIXEL_RIG.CAM_ELEV),
		cos(PIXEL_RIG.CAM_YAW) * cos(PIXEL_RIG.CAM_ELEV)
	)

	if _flame != null:
		_flame.visible = _flame_active
		if _flame_active:
			_flame.position = _world_pos + Vector3(0.0, 0.06, 0.0) + toward_cam * 0.36
			_flame.scale = Vector3.ONE * (1.0 + _pulse_energy * 0.32)
			if _flame_mat != null:
				_flame_mat.set_shader_parameter("u_col", flame_col)
				_flame_mat.set_shader_parameter("u_intensity", 0.92 * flick * pulse_boost)

	if _light != null:
		_light.visible = _light_active
		if _light_active:
			_light.position = _world_pos
			_light.light_color = light_col
			_light.light_energy = LAMP_LIGHT_BASE_ENERGY * flick * pulse_boost
	if _halo != null:
		_halo.visible = _light_active
		if _light_active:
			_halo.position = _world_pos + toward_cam * 0.38
			_halo.scale = Vector3.ONE * (1.0 + _pulse_energy * 0.42)
			if _halo_mat != null:
				_halo_mat.set_shader_parameter("u_col", halo_col)
				_halo_mat.set_shader_parameter("u_intensity", 0.55 * flick * pulse_boost)

	var cnt := 1 if _light_active else 0
	if cnt == 0 and _last_light_count == 0:
		return
	_last_light_count = cnt
	if _light_active:
		_pos_arr[0] = _world_pos
		_col_arr[0] = scatter_col * flick * pulse_boost
	if mist_mat != null:
		mist_mat.set_shader_parameter("u_light_pos", _pos_arr)
		mist_mat.set_shader_parameter("u_light_col", _col_arr)
		mist_mat.set_shader_parameter("u_light_count", cnt)
	if weather_ctrl != null:
		weather_ctrl.set_point_lights(_pos_arr, _col_arr, cnt)
