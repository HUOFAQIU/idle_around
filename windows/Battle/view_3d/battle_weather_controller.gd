class_name BattleWeatherController
extends RefCounted

const MAX_PARTICLES := 650

var lightning_enabled: bool = true

var _mist_mat: ShaderMaterial
var _post_mat: ShaderMaterial
var _mat_world: ShaderMaterial
var _grass_mat: ShaderMaterial
var _world_env: WorldEnvironment
var _sun_light: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _focus_dist: float = 78.0

var _slots: Array[ParticleSlot] = []
var _active_slot_idx: int = 0
var _target_visual: WeatherVisualPreset
var _from_visual: WeatherVisualPreset = WeatherVisualPreset.new()
var _blended_visual: WeatherVisualPreset = WeatherVisualPreset.new()
var _from_profile: WeatherTransitionProfile
var _to_profile: WeatherTransitionProfile
var _transition_elapsed: float = 0.0
var _transition_duration: float = 0.0
var _transitioning: bool = false
var _in_fade_start: float = 0.0
var _out_fade_start: float = 1.0
var _grass_wind_phase: float = 0.0

var _lightning_timer: float = 6.5
var _lightning_flash: float = 0.0
var _visual_dirty: bool = true
var _last_screen_fade: float = -1.0
var _last_bolt: float = -1.0


func init(
		world: Node3D,
		initial_visual: WeatherVisualPreset,
		focus_dist: float,
		scene: SceneBindings
) -> void:
	_focus_dist = focus_dist
	_world_env = scene.environment
	_sun_light = scene.sun
	_fill_light = scene.fill
	_mist_mat = scene.mist
	_post_mat = scene.post
	_mat_world = scene.ground
	_grass_mat = scene.grass

	_setup_particle_slots(world)
	set_visual_preset(initial_visual, true)


func get_active_visual() -> WeatherVisualPreset:
	return _target_visual


func get_active_particle_material() -> ShaderMaterial:
	if _slots.is_empty():
		return null
	return _slots[_active_slot_idx].mat


func get_outgoing_particle_material() -> ShaderMaterial:
	if _slots.size() < 2:
		return null
	return _slots[1 - _active_slot_idx].mat


func is_transitioning() -> bool:
	if _transitioning:
		return true
	if _slots.size() < 2:
		return false
	var active := _slots[_active_slot_idx]
	var outgoing := _slots[1 - _active_slot_idx]
	return active.fade < 0.999 or outgoing.fade > 0.002


func set_visual_preset(preset: WeatherVisualPreset, immediate: bool = false) -> void:
	var next_visual := preset if preset != null else WeatherVisualPreset.new()
	var active := _slots[_active_slot_idx] if not _slots.is_empty() else null
	var outgoing := _slots[1 - _active_slot_idx] if _slots.size() >= 2 else null

	if _target_visual == null or immediate or next_visual.transition_seconds <= 0.01:
		_apply_immediate_preset(next_visual, active, outgoing)
		return

	var prev_profile := _blended_visual.effective_transition_profile()
	_from_visual.copy_from(_blended_visual)
	_from_profile = prev_profile
	_to_profile = next_visual.effective_transition_profile()
	_target_visual = next_visual
	_transition_elapsed = 0.0
	_transition_duration = next_visual.transition_seconds
	_transitioning = true
	_lightning_flash = 0.0
	_lightning_timer = randf_range(1.5, minf(4.5, next_visual.lightning_interval_min))

	_transition_particles(active, outgoing, next_visual)

	_visual_dirty = true


func _transition_particles(
		active: ParticleSlot,
		outgoing: ParticleSlot,
		next_visual: WeatherVisualPreset
) -> void:
	if active != null and outgoing != null:
		if active.preset == next_visual:
			_in_fade_start = active.fade
			_out_fade_start = outgoing.fade
		elif outgoing.preset == next_visual and outgoing.fade > 0.002:
			_active_slot_idx = 1 - _active_slot_idx
			active = _slots[_active_slot_idx]
			outgoing = _slots[1 - _active_slot_idx]
			_in_fade_start = active.fade
			_out_fade_start = outgoing.fade
		else:
			_out_fade_start = active.fade
			_active_slot_idx = 1 - _active_slot_idx
			active = _slots[_active_slot_idx]
			active.preset = next_visual
			active.fade = 0.0
			_in_fade_start = 0.0
			_apply_particle_visual(active.mat, next_visual)
			active.sync_fade()


func _apply_immediate_preset(
		next_visual: WeatherVisualPreset,
		active: ParticleSlot,
		outgoing: ParticleSlot
) -> void:
	_target_visual = next_visual
	_from_visual.copy_from(next_visual)
	_blended_visual.copy_from(next_visual)
	_from_profile = next_visual.effective_transition_profile()
	_to_profile = _from_profile
	_transition_elapsed = 0.0
	_transition_duration = 0.0
	_transitioning = false
	_in_fade_start = 1.0
	_out_fade_start = 0.0
	_lightning_flash = 0.0
	_lightning_timer = randf_range(1.5, minf(4.5, next_visual.lightning_interval_min))
	if active != null:
		active.preset = next_visual
		active.fade = 1.0
		_apply_particle_visual(active.mat, next_visual)
		active.sync_fade()
	if outgoing != null:
		outgoing.preset = null
		outgoing.fade = 0.0
		outgoing.sync_fade()
	_apply_env_visual(_blended_visual)
	_visual_dirty = true


func update(rdt: float, paused: bool, screen_fade: float) -> void:
	if _target_visual == null:
		return

	if not paused:
		_grass_wind_phase += rdt * maxf(_blended_visual.grass_wind_mult, 0.0)
		if _grass_mat != null:
			_grass_mat.set_shader_parameter("u_wind_phase", _grass_wind_phase)

	_advance_transition(rdt, paused)

	var p := _blended_visual
	var can_lightning := _advance_lightning(p, rdt, paused)

	var bolt := _lightning_intensity(can_lightning)

	if not _visual_dirty and is_equal_approx(
			bolt,
			_last_bolt
	) and is_equal_approx(screen_fade, _last_screen_fade):
		return
	_visual_dirty = false
	_last_bolt = bolt
	_last_screen_fade = screen_fade

	_apply_lighting(p, bolt, screen_fade)


func _advance_transition(rdt: float, paused: bool) -> void:
	if _transitioning and not paused:
		_transition_elapsed += rdt
		var raw_t := clampf(_transition_elapsed / maxf(_transition_duration, 0.001), 0.0, 1.0)
		var lw := WeatherTransitionProfile.eval_window(
				raw_t, WeatherTransitionProfile.resolve_env_window(_from_profile, _to_profile, &"lighting")
		)
		var mw := WeatherTransitionProfile.eval_window(
				raw_t, WeatherTransitionProfile.resolve_env_window(_from_profile, _to_profile, &"mist")
		)
		var ww := WeatherTransitionProfile.eval_window(
				raw_t, WeatherTransitionProfile.resolve_env_window(_from_profile, _to_profile, &"wind")
		)
		var sw := WeatherTransitionProfile.eval_window(
				raw_t, WeatherTransitionProfile.resolve_env_window(_from_profile, _to_profile, &"surface")
		)
		_blended_visual.blend_channels(_from_visual, _target_visual, Vector4(lw, mw, ww, sw))
		_apply_env_visual(_blended_visual)
		_step_particle_slots(raw_t)
		_visual_dirty = true

		if raw_t >= 1.0:
			_transitioning = false
			_blended_visual.copy_from(_target_visual)
			_apply_env_visual(_blended_visual)
			if _slots.size() >= 2:
				var active := _slots[_active_slot_idx]
				var outgoing := _slots[1 - _active_slot_idx]
				active.fade = 1.0
				active.sync_fade()
				outgoing.preset = null
				outgoing.fade = 0.0
				outgoing.sync_fade()


func _advance_lightning(p: WeatherVisualPreset, rdt: float, paused: bool) -> bool:
	var can_lightning := (
			p.allow_lightning
			and lightning_enabled
			and (not _transitioning or _target_visual.allow_lightning)
	)
	if not paused:
		if can_lightning:
			_lightning_timer -= rdt
			if _lightning_timer <= 0.0:
				_lightning_flash = 1.0
				_lightning_timer = randf_range(p.lightning_interval_min, p.lightning_interval_max)
		_lightning_flash = maxf(0.0, _lightning_flash - rdt * 3.8)
	return can_lightning


func _lightning_intensity(can_lightning: bool) -> float:
	var bolt: float = 0.0
	if can_lightning and _lightning_flash > 0.01:
		var dbl := (
				1.0
				if (_lightning_flash > 0.65 or (_lightning_flash > 0.22 and _lightning_flash < 0.45))
				else 0.25
		)
		bolt = _lightning_flash * dbl
	return bolt


func _apply_lighting(p: WeatherVisualPreset, bolt: float, screen_fade: float) -> void:
	if _sun_light != null:
		_sun_light.light_color = p.sun_color.lerp(p.lightning_sun_color, bolt)
		_sun_light.light_energy = p.sun_energy + bolt * p.lightning_sun_boost
	if _fill_light != null:
		_fill_light.light_color = p.fill_color.lerp(p.lightning_sun_color, bolt * 0.85)
		_fill_light.light_energy = p.fill_energy + bolt * p.lightning_fill_boost
	if _world_env != null and _world_env.environment != null:
		_world_env.environment.ambient_light_energy = p.ambient_energy + bolt * p.lightning_ambient_boost

	if _post_mat != null:
		_post_mat.set_shader_parameter(
				"u_grade",
				Vector4(p.exposure + bolt * p.lightning_exposure_boost, p.saturation, p.vignette, screen_fade)
		)
		_post_mat.set_shader_parameter("u_lift", p.shadow_lift)
		_post_mat.set_shader_parameter(
				"u_levels",
				Vector3(p.levels_black / 255.0, p.levels_white / 255.0, maxf(p.levels_gamma, 0.01))
		)


func set_point_lights(
		positions: PackedVector3Array,
		colors: PackedVector3Array,
		count: int
) -> void:
	for slot in _slots:
		if slot.mat == null:
			continue
		slot.mat.set_shader_parameter("u_light_pos", positions)
		slot.mat.set_shader_parameter("u_light_col", colors)
		slot.mat.set_shader_parameter("u_light_count", count)


func _step_particle_slots(raw_t: float) -> void:
	if _slots.size() < 2:
		return
	var active := _slots[_active_slot_idx]
	var outgoing := _slots[1 - _active_slot_idx]
	var enter_w := _to_profile.enter_window(&"particles") if _to_profile != null else Vector2(0.5, 1.0)
	var exit_w := _from_profile.exit_window(&"particles") if _from_profile != null else Vector2(0.0, 0.42)

	var in_progress := WeatherTransitionProfile.eval_window(raw_t, enter_w)
	if _in_fade_start > 0.002:
		# why: 中途反切回未淡完的原天气时从当前透明度平滑拉回，避免先降回零再淡入
		in_progress = WeatherTransitionProfile.eval_window(
				raw_t,
				Vector2(0.0, maxf(enter_w.y - enter_w.x, 0.35))
		)
	active.fade = lerpf(_in_fade_start, 1.0, in_progress)
	active.sync_fade()

	if outgoing.preset != null:
		var out_progress := WeatherTransitionProfile.eval_window(raw_t, exit_w)
		outgoing.fade = _out_fade_start * (1.0 - out_progress)
		if outgoing.fade <= 0.002:
			outgoing.fade = 0.0
			outgoing.preset = null
		outgoing.sync_fade()


func _apply_env_visual(p: WeatherVisualPreset) -> void:
	if _world_env != null and _world_env.environment != null:
		_world_env.environment.background_color = p.background_color
		_world_env.environment.ambient_light_color = p.ambient_color
		_world_env.environment.ambient_light_energy = p.ambient_energy

	if _mist_mat != null:
		_mist_mat.set_shader_parameter("u_mist_amb", Vector3(p.mist_color.r, p.mist_color.g, p.mist_color.b))
		_mist_mat.set_shader_parameter(
				"u_mist",
				Vector4(p.mist_base_y, p.mist_scale_h, p.mist_density, p.mist_gain)
		)

	if _mat_world != null:
		_mat_world.set_shader_parameter("u_wet", p.ground_wetness)
		_mat_world.set_shader_parameter("u_wind", p.wind_strength)
	if _grass_mat != null:
		_grass_mat.set_shader_parameter("u_wind_mult", p.grass_wind_mult)
		_grass_mat.set_shader_parameter("u_weather_tint", Vector3(p.grass_tint.r, p.grass_tint.g, p.grass_tint.b))
		_grass_mat.set_shader_parameter("u_weather_tint_amount", p.grass_tint_amount)
		_grass_mat.set_shader_parameter("u_grass_roughness", p.grass_roughness)
	for slot in _slots:
		if slot.mat != null:
			slot.mat.set_shader_parameter(
					"u_amb",
					Vector3(p.particle_ambient.r, p.particle_ambient.g, p.particle_ambient.b)
			)


func _apply_particle_visual(mat: ShaderMaterial, p: WeatherVisualPreset) -> void:
	if mat == null or p == null:
		return
	mat.set_shader_parameter("u_n", Vector2(p.particle_a_ratio, p.particle_b_ratio))
	mat.set_shader_parameter("u_vel_a", p.particle_a_vel)
	mat.set_shader_parameter("u_vel_b", p.particle_b_vel)
	mat.set_shader_parameter("u_sway_a", p.particle_a_sway)
	mat.set_shader_parameter("u_sway_b", p.particle_b_sway)
	mat.set_shader_parameter("u_size_a", p.particle_a_size)
	mat.set_shader_parameter("u_size_b", p.particle_b_size)
	mat.set_shader_parameter(
			"u_col_a",
			Vector4(p.particle_a_color.r, p.particle_a_color.g, p.particle_a_color.b, p.particle_a_color.a)
	)
	mat.set_shader_parameter(
			"u_col_b",
			Vector4(p.particle_b_color.r, p.particle_b_color.g, p.particle_b_color.b, p.particle_b_color.a)
	)
	mat.set_shader_parameter(
			"u_al_a",
			Vector3(p.particle_a_alpha, p.particle_a_twinkle, p.particle_a_stretch)
	)
	mat.set_shader_parameter(
			"u_al_b",
			Vector3(p.particle_b_alpha, p.particle_b_twinkle, p.particle_b_stretch)
	)
	mat.set_shader_parameter("u_ya", p.particle_a_y_range)
	mat.set_shader_parameter("u_yb", p.particle_b_y_range)


func _setup_particle_slots(world: Node3D) -> void:
	_slots.clear()
	var wx_sh := load("res://windows/Battle/shaders/weather.gdshader") as Shader
	if wx_sh == null:
		return
	var slot_names := ["WeatherParticlesA", "WeatherParticlesB"]
	var slot_seeds := [4242, 8484]
	for idx in 2:
		_slots.append(_create_particle_slot(world, wx_sh, slot_names[idx], slot_seeds[idx]))
	_active_slot_idx = 0


func _create_particle_slot(
		world: Node3D,
		wx_sh: Shader,
		node_name: String,
		seed_val: int
) -> ParticleSlot:
	var qm := QuadMesh.new()
	qm.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = qm
	mm.instance_count = MAX_PARTICLES
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	for wi in range(MAX_PARTICLES):
		mm.set_instance_transform(wi, Transform3D.IDENTITY)
		mm.set_instance_custom_data(
				wi,
				Color(rng.randf(), rng.randf(), rng.randf(), (float(wi) + 0.5) / float(MAX_PARTICLES))
		)

	var mat := ShaderMaterial.new()
	mat.shader = wx_sh
	mat.set_shader_parameter("u_light_count", 0)
	mat.set_shader_parameter("u_focus_dist", _focus_dist)
	mat.set_shader_parameter("u_fade", 0.0)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 16384.0
	mmi.visible = false
	world.add_child(mmi)

	var slot := ParticleSlot.new()
	slot.mmi = mmi
	slot.mat = mat
	return slot


class ParticleSlot:
	extends RefCounted

	var mmi: MultiMeshInstance3D
	var mat: ShaderMaterial
	var preset: WeatherVisualPreset
	var fade: float = 0.0
	var last_fade: float = -1.0

	func sync_fade() -> void:
		if mat == null or mmi == null:
			return
		var visible_now := fade > 0.002 and preset != null
		mmi.visible = visible_now
		if not is_equal_approx(fade, last_fade):
			last_fade = fade
			mat.set_shader_parameter("u_fade", fade)


class SceneBindings:
	var environment: WorldEnvironment
	var sun: DirectionalLight3D
	var fill: DirectionalLight3D
	var mist: ShaderMaterial
	var post: ShaderMaterial
	var ground: ShaderMaterial
	var grass: ShaderMaterial
