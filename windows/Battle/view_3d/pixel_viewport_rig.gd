class_name PixelViewportRig
extends RefCounted

const CAM_YAW := PI * 0.25
const CAM_ELEV := deg_to_rad(38.0)
const DEFAULT_CAM_DIST := 78.0
const MAX_IH := 620
const MAX_PIX := 690000.0

const PASS_PRIORITY_DOF: int = -20
const PASS_PRIORITY_AO: int = 125
const PASS_PRIORITY_MIST: int = 126

const POST_SHADER_PATH := "res://windows/Battle/shaders/post_process.gdshader"
const AO_SHADER_PATH := "res://windows/Battle/shaders/atmo_ao.gdshader"
const MIST_SHADER_PATH := "res://windows/Battle/shaders/atmo_mist.gdshader"
const DOF_SHADER_PATH := "res://windows/Battle/shaders/atmo_dof.gdshader"

var sub_vp: SubViewport
var cam: Camera3D
var post_rect: TextureRect
var post_mat: ShaderMaterial
var ao_mat: ShaderMaterial
var mist_mat: ShaderMaterial
var dof_mat: ShaderMaterial
var dof_mesh: MeshInstance3D

var cam_dist: float = DEFAULT_CAM_DIST
var post_pixel_enabled: bool = true
var dof_enabled: bool = true
var dof_far_start: float = 3.6
var dof_far_range: float = 12.5
var dof_max_radius: float = 7.0

var sub_texel := Vector2.ZERO
var dither_ofs := Vector2.ZERO

var _last_sub_texel := Vector2(INF, INF)
var _last_dither_ofs := Vector2(INF, INF)
var _last_display_size := Vector2.ZERO
var _last_texel_scale_override: float = 0.0
var _static_post_dirty: bool = true


func setup(
		vp: SubViewport,
		camera: Camera3D,
		rect: TextureRect,
		enable_atmosphere: bool = true,
		p_cam_dist: float = DEFAULT_CAM_DIST
) -> void:
	sub_vp = vp
	cam = camera
	post_rect = rect
	cam_dist = p_cam_dist

	if sub_vp != null:
		sub_vp.use_hdr_2d = post_pixel_enabled

	post_mat = ShaderMaterial.new()
	post_mat.shader = load(POST_SHADER_PATH) as Shader
	if post_rect != null and sub_vp != null:
		post_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		post_rect.texture = sub_vp.get_texture()
		post_rect.material = post_mat if post_pixel_enabled else null

	if enable_atmosphere and cam != null:
		_attach_atmosphere_passes()
	_static_post_dirty = true


func set_active(active: bool) -> void:
	if sub_vp == null:
		return
	var mode := SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if sub_vp.render_target_update_mode != mode:
		sub_vp.render_target_update_mode = mode


func set_post_pixel_enabled(enabled: bool) -> void:
	post_pixel_enabled = enabled
	if sub_vp != null:
		sub_vp.use_hdr_2d = post_pixel_enabled
	if post_rect != null:
		post_rect.material = post_mat if post_pixel_enabled else null
	if _last_display_size.x > 0.0 and _last_display_size.y > 0.0:
		resize_to_display(_last_display_size, _last_texel_scale_override)
	_static_post_dirty = true


func set_dof_params(enabled: bool, far_start: float, far_range: float, max_radius: float) -> void:
	dof_enabled = enabled
	dof_far_start = far_start
	dof_far_range = far_range
	dof_max_radius = max_radius
	if dof_mesh != null:
		dof_mesh.visible = dof_enabled
	_static_post_dirty = true


func toggle_dof() -> bool:
	dof_enabled = not dof_enabled
	if dof_mesh != null:
		dof_mesh.visible = dof_enabled
	_static_post_dirty = true
	return dof_enabled


func resize_to_display(display_size: Vector2, texel_scale_override: float = 0.0) -> Vector2i:
	if sub_vp == null or post_mat == null:
		return Vector2i.ZERO
	_last_display_size = display_size
	_last_texel_scale_override = texel_scale_override
	var dw := maxf(display_size.x, 2.0)
	var dh := maxf(display_size.y, 2.0)
	var iw: int
	var ih: int
	if not post_pixel_enabled:
		iw = maxi(int(roundf(dw)), 2)
		ih = maxi(int(roundf(dh)), 2)
	elif texel_scale_override > 0.0:
		ih = maxi(int(roundf(dh / texel_scale_override)), 160)
		iw = maxi(int(roundf(float(ih) * (dw / dh))), 240)
	else:
		var texel := maxf(2.0, maxf(sqrt(dw * dh / MAX_PIX), minf(dw, dh) / float(MAX_IH)))
		ih = maxi(int(roundf(dh / texel)), mini(int(dh), 240))
		iw = maxi(int(roundf(float(ih) * (dw / dh))), 320)
		if iw > 1500:
			ih = maxi(240, int(roundf(float(ih) * 1500.0 / float(iw))))
			iw = 1500
	sub_vp.size = Vector2i(iw, ih)
	post_mat.set_shader_parameter("u_tex_size", Vector2(iw, ih))
	post_mat.set_shader_parameter("u_out_size", Vector2(dw, dh))
	var inv_px := Vector2(1.0 / float(iw), 1.0 / float(ih))
	if ao_mat != null:
		ao_mat.set_shader_parameter("u_px", inv_px)
	if dof_mat != null:
		dof_mat.set_shader_parameter("u_px", inv_px)
	_static_post_dirty = true
	return sub_vp.size


func update_ortho_camera(view_h: float, base_target: Vector3) -> void:
	if cam == null or sub_vp == null:
		return
	var sy := sin(CAM_YAW)
	var cy := cos(CAM_YAW)
	var c_dir := Vector3(cos(CAM_ELEV) * sy, sin(CAM_ELEV), cos(CAM_ELEV) * cy)
	var c_right := Vector3(cy, 0.0, -sy)
	var c_up := Vector3(-sin(CAM_ELEV) * sy, cos(CAM_ELEV), -sin(CAM_ELEV) * cy)

	var target := base_target
	if post_pixel_enabled:
		var px := view_h / maxf(float(sub_vp.size.y), 1.0)
		var u := target.dot(c_right)
		var v := target.dot(c_up)
		var su := roundf(u / px) * px
		var sv := roundf(v / px) * px
		sub_texel = Vector2((u - su) / px, (v - sv) / px)
		dither_ofs = Vector2(fposmod(roundf(su / px), 8.0), fposmod(roundf(sv / px), 8.0))
		target += c_right * (su - u) + c_up * (sv - v)
	else:
		sub_texel = Vector2.ZERO
		dither_ofs = Vector2.ZERO
	if not is_equal_approx(cam.size, view_h):
		_static_post_dirty = true
	cam.size = view_h
	cam.look_at_from_position(target + c_dir * cam_dist, target, Vector3.UP)


func sync_frame_uniforms() -> void:
	_sync_dither_uniforms()

	if not _static_post_dirty or sub_vp == null or cam == null:
		return
	_static_post_dirty = false

	if ao_mat != null:
		var px_w := cam.size / maxf(float(sub_vp.size.y), 1.0)
		var ao_rad := clampf(0.85 / maxf(px_w, 0.005), 8.0, 26.0)
		ao_mat.set_shader_parameter("u_ao", Vector3(1.0, ao_rad, 0.7))
		ao_mat.set_shader_parameter(
				"u_dof_fade",
				Vector4(cam_dist, dof_far_start, dof_far_range, 1.0 if dof_enabled else 0.0)
		)

	if dof_mat != null:
		var max_r := clampf(
				minf(float(sub_vp.size.y), float(sub_vp.size.x) * 1.6) * 0.012,
				2.0,
				dof_max_radius
		)
		dof_mat.set_shader_parameter("u_dof", Vector4(cam_dist, dof_far_start, dof_far_range, max_r))
		dof_mat.set_shader_parameter("u_near", Vector4(9.0, 16.0, 0.6, 0.25))


func _sync_dither_uniforms() -> void:
	if post_mat != null:
		if not sub_texel.is_equal_approx(_last_sub_texel):
			_last_sub_texel = sub_texel
			post_mat.set_shader_parameter("u_sub", sub_texel)
		if not dither_ofs.is_equal_approx(_last_dither_ofs):
			_last_dither_ofs = dither_ofs
			post_mat.set_shader_parameter("u_dither_ofs", dither_ofs)
			if ao_mat != null:
				ao_mat.set_shader_parameter("u_dither", dither_ofs)
			if dof_mat != null:
				dof_mat.set_shader_parameter("u_dither", dither_ofs)


func _attach_atmosphere_passes() -> void:
	var mq := QuadMesh.new()
	mq.size = Vector2(2.0, 2.0)

	var ao_sh := load(AO_SHADER_PATH) as Shader
	if ao_sh != null:
		var ao_mesh := _make_fullscreen_quad(mq, ao_sh, PASS_PRIORITY_AO)
		ao_mat = ao_mesh.material_override as ShaderMaterial
		cam.add_child(ao_mesh)

	var mist_sh := load(MIST_SHADER_PATH) as Shader
	if mist_sh != null:
		var mist_mesh := _make_fullscreen_quad(mq, mist_sh, PASS_PRIORITY_MIST)
		mist_mat = mist_mesh.material_override as ShaderMaterial
		mist_mat.set_shader_parameter("u_light_count", 0)
		cam.add_child(mist_mesh)

	var dof_sh := load(DOF_SHADER_PATH) as Shader
	if dof_sh != null:
		dof_mesh = _make_fullscreen_quad(mq, dof_sh, PASS_PRIORITY_DOF)
		dof_mat = dof_mesh.material_override as ShaderMaterial
		dof_mesh.visible = dof_enabled
		cam.add_child(dof_mesh)


func _make_fullscreen_quad(mq: QuadMesh, shader: Shader, priority: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mq
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = priority
	mi.material_override = mat
	return mi
