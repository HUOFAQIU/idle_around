class_name FxSpiritsPool
extends RefCounted

enum Style {
	MELEE,
	AOE,
	RANGED,
	SELF,
}

const SPIRIT_DEPTH_SHADER := preload("res://windows/Battle/shaders/soul_spirit_depth.gdshader")
const SPIRIT_COLOR_SHADER := preload("res://windows/Battle/shaders/soul_spirit.gdshader")

const PASS_PRIORITY_DEPTH: int = 120
const PASS_PRIORITY_COLOR: int = 121
const POOL_SIZE: int = 14
const DEFAULT_COLOR := Color(0.14, 0.90, 0.78, 1.0)
const COLOR_POISON := Color(0.24, 0.94, 0.44, 1.0)
const COLOR_BURN := Color(1.0, 0.46, 0.16, 1.0)
const COLOR_FREEZE := Color(0.36, 0.82, 1.0, 1.0)
const COLOR_HEAL := Color(0.46, 0.98, 0.62, 1.0)
const COLOR_SLOW := Color(0.56, 0.70, 1.0, 1.0)
const COLOR_HASTE := Color(0.98, 0.84, 0.30, 1.0)
const COLOR_WEAPON := Color(0.42, 0.86, 1.0, 1.0)
const EYE_COLOR_DEFAULT := Color(1.0, 0.28, 0.14, 1.0)
const EYE_COLOR_WARM_ALT := Color(1.0, 0.95, 0.55, 1.0)
const MESH_EYE_VERTEX_COLOR := Color(1.0, 0.28, 0.16, 0.0)

const MESH_WOLF_PATH := "res://windows/Battle/assets/models/units/wolf.res"
const MESH_BRUTE_PATH := "res://windows/Battle/assets/models/units/brute.res"
const MESH_SNAKE_PATH := "res://base_mods/core/monsters/snake/snake.res"
const MESH_RAT_PATH := "res://windows/Battle/assets/models/units/rat.res"

var _nodes: Array[MeshInstance3D] = []
var _depth_mats: Array[ShaderMaterial] = []
var _color_mats: Array[ShaderMaterial] = []
var _active: Array[bool] = []
var _age: Array[float] = []
var _duration: Array[float] = []
var _style: Array[Style] = []
var _origin: Array[Vector3] = []
var _target: Array[Vector3] = []
var _base_scale: Array[float] = []
var _side_sign: Array[float] = []
var _orbit_start: Array[float] = []
var _next_idx: int = 0
var _default_mesh: ArrayMesh
var _mesh_cache: Dictionary = {}


func init(owner: Node3D) -> void:
	_default_mesh = _build_default_spirit_mesh()
	_nodes.clear()
	_depth_mats.clear()
	_color_mats.clear()
	_active.clear()
	_age.clear()
	_duration.clear()
	_style.clear()
	_origin.clear()
	_target.clear()
	_base_scale.clear()
	_side_sign.clear()
	_orbit_start.clear()
	for i in POOL_SIZE:
		var depth_mat := ShaderMaterial.new()
		depth_mat.shader = SPIRIT_DEPTH_SHADER
		depth_mat.render_priority = PASS_PRIORITY_DEPTH

		var color_mat := ShaderMaterial.new()
		color_mat.shader = SPIRIT_COLOR_SHADER
		color_mat.render_priority = PASS_PRIORITY_COLOR
		depth_mat.next_pass = color_mat

		var mi := MeshInstance3D.new()
		mi.name = "FxSpirit_%d" % i
		mi.mesh = _default_mesh
		mi.material_override = depth_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 4.0
		mi.visible = false
		owner.add_child(mi)

		_nodes.append(mi)
		_depth_mats.append(depth_mat)
		_color_mats.append(color_mat)
		_active.append(false)
		_age.append(0.0)
		_duration.append(0.62)
		_style.append(Style.MELEE)
		_origin.append(Vector3.ZERO)
		_target.append(Vector3.ZERO)
		_base_scale.append(1.0)
		_side_sign.append(1.0)
		_orbit_start.append(0.0)


func clear() -> void:
	for i in _nodes.size():
		_active[i] = false
		_age[i] = 0.0
		if _nodes[i] != null and is_instance_valid(_nodes[i]):
			_nodes[i].visible = false


func resolve_mesh_for_soul(soul: SoulData) -> Mesh:
	if soul == null:
		return _default_mesh
	if soul.spirit_mesh != null:
		return soul.spirit_mesh
	if soul.types.has(&"Soul.types.Wolf") or soul.content_id == &"kong_lang_soul" or soul.content_id == &"mu_lang_soul":
		return _load_cached_mesh(MESH_WOLF_PATH)
	if soul.content_id == &"shi_tou_ren_soul":
		return _load_cached_mesh(MESH_BRUTE_PATH)
	if soul.content_id == &"du_ya_soul":
		return _load_cached_mesh(MESH_SNAKE_PATH)
	if soul.content_id == &"song_shu_soul":
		return _load_cached_mesh(MESH_RAT_PATH)
	return _default_mesh


static func resolve_color_for_soul(soul: SoulData) -> Color:
	if soul == null:
		return DEFAULT_COLOR
	if not soul.spirit_color.is_equal_approx(DEFAULT_COLOR):
		return soul.spirit_color
	if soul.tags.has(&"Soul.tags.Poison"):
		return COLOR_POISON
	if soul.tags.has(&"Soul.tags.Burn"):
		return COLOR_BURN
	if soul.tags.has(&"Soul.tags.Freeze"):
		return COLOR_FREEZE
	if soul.tags.has(&"Soul.tags.Heal"):
		return COLOR_HEAL
	if soul.tags.has(&"Soul.tags.Slow"):
		return COLOR_SLOW
	if soul.tags.has(&"Soul.tags.Haste"):
		return COLOR_HASTE
	if soul.types.has(&"Soul.types.Weapon"):
		return COLOR_WEAPON
	return DEFAULT_COLOR


func spawn(
	origin_pos: Vector3,
	target_pos: Vector3,
	mesh: Mesh = null,
	color: Color = DEFAULT_COLOR,
	scale_val: float = 1.35,
	style: Style = Style.MELEE
) -> void:
	if _nodes.is_empty():
		return
	var idx := _next_idx % POOL_SIZE
	_next_idx += 1
	var mi := _nodes[idx]
	var cmat := _color_mats[idx]
	if mi == null or not is_instance_valid(mi):
		return

	mi.mesh = mesh if mesh != null else _default_mesh
	cmat.set_shader_parameter("u_spirit_color", color)
	cmat.set_shader_parameter("u_rim_color", color.lightened(0.48))
	var eye_col := EYE_COLOR_WARM_ALT if (color.r > 0.75 and color.g < 0.6) else EYE_COLOR_DEFAULT
	cmat.set_shader_parameter("u_eye_color", eye_col)

	var dur := 0.62
	match style:
		Style.AOE:
			dur = 0.68
		Style.RANGED:
			dur = 0.52
		Style.SELF:
			dur = 0.60

	_active[idx] = true
	_age[idx] = 0.0
	_duration[idx] = dur
	_style[idx] = style
	_origin[idx] = origin_pos
	_target[idx] = target_pos
	_base_scale[idx] = clampf(scale_val, 0.45, 3.5)
	_side_sign[idx] = -1.0 if (idx % 2 == 0) else 1.0
	_orbit_start[idx] = fposmod(float(idx) * 2.1, TAU)
	mi.visible = true
	_apply_frame(idx, 0.0)


func step(dt: float) -> void:
	for i in _nodes.size():
		if not _active[i]:
			continue
		_age[i] += dt
		if _age[i] >= _duration[i]:
			_active[i] = false
			if _nodes[i] != null and is_instance_valid(_nodes[i]):
				_nodes[i].visible = false
			continue
		_apply_frame(i, _age[i])


func _apply_frame(idx: int, t: float) -> void:
	var mi := _nodes[idx]
	if mi == null or not is_instance_valid(mi):
		return
	var orig := _origin[idx]
	var tgt := _target[idx]
	var to_t := tgt - orig
	to_t.y = 0.0
	var dist := to_t.length()
	var dir := to_t / dist if dist > 0.001 else Vector3(0.0, 0.0, 1.0)
	var right := Vector3(-dir.z, 0.0, dir.x)
	var yaw := atan2(dir.x, dir.z)

	var dur := _duration[idx]
	var sc := _base_scale[idx]
	var sgn := _side_sign[idx]
	var style: Style = _style[idx]

	var pos := orig
	var pitch := 0.0
	var alpha := 0.88
	var dissolve := 0.0
	var lunge := 0.0
	var anim_phase := t * 14.0
	var anim_swing := 0.0
	var anim_move := 0.0

	match style:
		Style.MELEE:
			var t_rise := dur * 0.21
			var t_strike := dur * 0.56
			var reach := clampf(dist - 0.65, 0.85, 5.2)
			var start_pos := orig + right * (sgn * 0.55) + dir * 0.25 + Vector3(0.0, 0.14, 0.0)
			if t < t_rise:
				var u := t / t_rise
				var eu := 1.0 - pow(1.0 - u, 3.0)
				pos = start_pos + Vector3(0.0, eu * 0.26, 0.0)
				sc *= lerpf(0.55, 1.0, eu)
				alpha = lerpf(0.25, 0.90, eu)
				dissolve = lerpf(0.72, 0.0, eu)
				pitch = lerpf(-0.08, -0.18, eu)
				anim_swing = lerpf(1.0, 0.72, eu)
				anim_move = 0.35
			elif t < t_strike:
				var u := (t - t_rise) / (t_strike - t_rise)
				var eu := 1.0 - pow(1.0 - u, 2.2)
				var arc_y := sin(u * PI) * clampf(reach * 0.24, 0.30, 1.05)
				var side_pull := lerpf(sgn * 0.55, sgn * 0.12, eu)
				pos = orig + right * side_pull + dir * (0.25 + reach * eu) + Vector3(0.0, 0.40 + arc_y, 0.0)
				sc *= lerpf(1.0, 1.14, sin(u * PI * 0.5))
				alpha = 0.94
				dissolve = 0.0
				lunge = sin(u * PI * 0.5)
				pitch = lerpf(-0.18, 0.22, eu)
				anim_swing = lerpf(0.72, 0.12, eu)
				anim_move = 1.0
			else:
				var u := (t - t_strike) / maxf(dur - t_strike, 0.01)
				var eu := 1.0 - pow(1.0 - u, 2.0)
				pos = orig + right * (sgn * 0.12) + dir * (0.25 + reach + eu * 0.50) + Vector3(0.0, 0.40 + u * 0.48, 0.0)
				sc *= lerpf(1.14, 1.24, u)
				alpha = lerpf(0.92, 0.0, u * u)
				dissolve = pow(u, 1.15)
				lunge = lerpf(1.0, 0.15, u)
				pitch = lerpf(0.22, -0.05, u)
				anim_swing = lerpf(0.12, 0.0, u)
				anim_move = lerpf(0.8, 0.15, u)

		Style.AOE:
			var t_rise := dur * 0.28
			var t_slam := dur * 0.54
			var anchor := orig + dir * 0.72 + right * (sgn * 0.25)
			if t < t_rise:
				var u := t / t_rise
				var eu := 1.0 - pow(1.0 - u, 2.5)
				pos = anchor + Vector3(0.0, 0.20 + eu * 0.92, 0.0)
				sc *= lerpf(0.60, 1.18, eu)
				alpha = lerpf(0.25, 0.92, eu)
				dissolve = lerpf(0.70, 0.0, eu)
				pitch = lerpf(-0.10, -0.26, eu)
				anim_swing = lerpf(1.0, 0.65, eu)
			elif t < t_slam:
				var u := (t - t_rise) / (t_slam - t_rise)
				var eu := u * u * u
				pos = anchor + dir * (eu * 0.45) + Vector3(0.0, lerpf(1.12, 0.08, eu), 0.0)
				sc *= lerpf(1.18, 1.32, eu)
				alpha = 0.95
				dissolve = 0.0
				lunge = eu
				pitch = lerpf(-0.26, 0.28, eu)
				anim_swing = lerpf(0.65, 0.10, eu)
			else:
				var u := (t - t_slam) / maxf(dur - t_slam, 0.01)
				pos = anchor + dir * 0.45 + Vector3(0.0, 0.08 + u * 0.55, 0.0)
				sc *= lerpf(1.32, 1.42, u)
				alpha = lerpf(0.95, 0.0, u * u)
				dissolve = pow(u, 1.1)
				lunge = lerpf(1.0, 0.0, u)
				pitch = lerpf(0.28, 0.0, u)
				anim_swing = lerpf(0.10, 0.0, u)

		Style.RANGED:
			var t_rise := dur * 0.24
			var t_fire := dur * 0.56
			var flank := orig + right * (sgn * 0.68) + dir * 0.40 + Vector3(0.0, 0.42, 0.0)
			if t < t_rise:
				var u := t / t_rise
				var eu := 1.0 - pow(1.0 - u, 3.0)
				pos = flank + Vector3(0.0, eu * 0.22, 0.0)
				sc *= lerpf(0.55, 1.0, eu)
				alpha = lerpf(0.25, 0.90, eu)
				dissolve = lerpf(0.75, 0.0, eu)
				pitch = -0.10
				anim_swing = lerpf(1.0, 0.65, eu)
			elif t < t_fire:
				var u := (t - t_rise) / (t_fire - t_rise)
				var eu := sin(u * PI * 0.5)
				pos = flank + dir * (eu * 0.95) + Vector3(0.0, 0.22 + eu * 0.08, 0.0)
				sc *= lerpf(1.0, 1.10, eu)
				alpha = 0.92
				lunge = eu
				pitch = lerpf(-0.10, 0.14, eu)
				anim_swing = lerpf(0.65, 0.15, eu)
				anim_move = 0.6
			else:
				var u := (t - t_fire) / maxf(dur - t_fire, 0.01)
				pos = flank + dir * (0.95 + u * 0.35) + Vector3(0.0, 0.30 + u * 0.45, 0.0)
				sc *= lerpf(1.10, 1.20, u)
				alpha = lerpf(0.90, 0.0, u * u)
				dissolve = pow(u, 1.15)
				lunge = lerpf(1.0, 0.0, u)
				pitch = lerpf(0.14, -0.06, u)

		Style.SELF:
			var u := clampf(t / maxf(dur, 0.01), 0.0, 1.0)
			var ang := _orbit_start[idx] + u * 2.1 * sgn
			var rad := lerpf(0.85, 1.05, sin(u * PI))
			pos = orig + Vector3(cos(ang) * rad, 0.28 + u * 0.95, sin(ang) * rad)
			var tan_dir := Vector3(-sin(ang) * sgn, 0.0, cos(ang) * sgn)
			yaw = atan2(tan_dir.x, tan_dir.z)
			sc *= lerpf(0.55, 1.05, sin(minf(u * 2.2, 1.0) * PI * 0.5))
			if u < 0.22:
				var ru := u / 0.22
				alpha = lerpf(0.25, 0.88, ru)
				dissolve = lerpf(0.75, 0.0, ru)
			elif u < 0.65:
				alpha = 0.88
				dissolve = 0.0
			else:
				var fu := (u - 0.65) / 0.35
				alpha = lerpf(0.88, 0.0, fu * fu)
				dissolve = pow(fu, 1.1)
			anim_move = 0.75

	mi.position = pos
	mi.rotation = Vector3(pitch, yaw, 0.0)
	mi.scale = Vector3.ONE * sc
	_sync_shader_params(idx, alpha, dissolve, lunge, anim_phase, anim_swing, anim_move, t)


func _sync_shader_params(
	idx: int,
	alpha: float,
	dissolve: float,
	lunge: float,
	anim_phase: float,
	anim_swing: float,
	anim_move: float,
	t: float
) -> void:
	for mat in [_depth_mats[idx], _color_mats[idx]]:
		mat.set_shader_parameter("u_alpha", alpha)
		mat.set_shader_parameter("u_dissolve", dissolve)
		mat.set_shader_parameter("u_lunge", lunge)
		mat.set_shader_parameter("u_anim_phase", anim_phase)
		mat.set_shader_parameter("u_anim_swing", anim_swing)
		mat.set_shader_parameter("u_anim_move", anim_move)
		mat.set_shader_parameter("u_time", t)


func _load_cached_mesh(path: String) -> Mesh:
	if _mesh_cache.has(path):
		var cached: Variant = _mesh_cache[path]
		return cached as Mesh if cached is Mesh else _default_mesh
	var loaded: Mesh = null
	if ResourceLoader.exists(path):
		loaded = load(path) as Mesh
	_mesh_cache[path] = loaded
	return loaded if loaded != null else _default_mesh


static func _build_default_spirit_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var rings: Array = [
		[0.10, 0.015, 0.015, -0.62, 0.35],
		[0.26, 0.09, 0.11, -0.44, 0.48],
		[0.48, 0.19, 0.20, -0.26, 0.65],
		[0.72, 0.31, 0.26, -0.08, 0.82],
		[0.94, 0.35, 0.28, 0.04, 0.95],
		[1.14, 0.25, 0.25, 0.14, 1.00],
		[1.30, 0.21, 0.23, 0.18, 0.98],
		[1.45, 0.11, 0.14, 0.14, 0.90],
		[1.54, 0.015, 0.015, 0.06, 0.82],
	]
	const SEGS: int = 12
	var ring_count := rings.size()
	var verts: Array = []
	var colors: Array = []
	for r in ring_count:
		var spec: Array = rings[r]
		var ry := float(spec[0])
		var rx := float(spec[1])
		var rz := float(spec[2])
		var zo := float(spec[3])
		var sh := float(spec[4])
		var row_v: Array[Vector3] = []
		var row_c: Array[Color] = []
		for s in SEGS:
			var ang := (float(s) / float(SEGS)) * TAU
			var ca := cos(ang)
			var sa := sin(ang)
			var fin := 1.0 + (0.18 * maxf(0.0, -sa) if r == 3 or r == 4 else 0.0)
			var p := Vector3(ca * rx * fin, ry, sa * rz * fin + zo)
			row_v.append(p)
			row_c.append(Color(sh, sh, sh, 1.0))
		verts.append(row_v)
		colors.append(row_c)

	var normals: Array = []
	for r in ring_count:
		var row_n: Array[Vector3] = []
		for _s in SEGS:
			row_n.append(Vector3.ZERO)
		normals.append(row_n)

	for r in ring_count - 1:
		for s in SEGS:
			var s_next := (s + 1) % SEGS
			var p00: Vector3 = verts[r][s]
			var p01: Vector3 = verts[r][s_next]
			var p10: Vector3 = verts[r + 1][s]
			var p11: Vector3 = verts[r + 1][s_next]
			var n1 := (p01 - p10).cross(p00 - p10)
			var n2 := (p11 - p10).cross(p01 - p10)
			normals[r + 1][s] += n1 + n2
			normals[r][s] += n1
			normals[r][s_next] += n1 + n2
			normals[r + 1][s_next] += n2

	for r in ring_count:
		for s in SEGS:
			var n: Vector3 = normals[r][s]
			normals[r][s] = n.normalized() if n.length_squared() > 1e-8 else Vector3.UP

	for r in ring_count - 1:
		for s in SEGS:
			var s_next := (s + 1) % SEGS
			var tri_a: Array = [[r + 1, s], [r, s], [r, s_next]]
			var tri_b: Array = [[r + 1, s], [r, s_next], [r + 1, s_next]]
			for tri in [tri_a, tri_b]:
				for idx_pair in tri:
					var rr := int(idx_pair[0])
					var ss := int(idx_pair[1])
					st.set_normal(normals[rr][ss])
					st.set_color(colors[rr][ss])
					st.add_vertex(verts[rr][ss])

	for sgn in [-1.0, 1.0]:
		var c := Vector3(sgn * 0.085, 1.27, 0.42)
		var top_e := c + Vector3(0.0, 0.040, -0.006)
		var right_e := c + Vector3(0.042, -0.004, -0.012 if sgn > 0.0 else 0.002)
		var bot_e := c + Vector3(0.0, -0.028, 0.006)
		var left_e := c + Vector3(-0.042, -0.004, 0.002 if sgn > 0.0 else -0.012)
		var eye_n := Vector3(sgn * 0.22, 0.08, 1.0).normalized()
		for tri in [[top_e, right_e, bot_e], [top_e, bot_e, left_e]]:
			for p in tri:
				st.set_normal(eye_n)
				st.set_color(MESH_EYE_VERTEX_COLOR)
				st.add_vertex(p)

	return st.commit()
