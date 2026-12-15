class_name WorkbenchStageGuides
extends RefCounted

var renderer: WorkbenchStageRenderer


var guide_mi: MeshInstance3D
var _guide_mesh: ImmediateMesh
var _guide_mat: StandardMaterial3D
var nine_rings_overlay: Control
var show_nine_rings: bool = false
var show_guides: bool = false


func setup_guides() -> void:
	_guide_mesh = ImmediateMesh.new()
	_guide_mat = StandardMaterial3D.new()
	_guide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_guide_mat.vertex_color_use_as_albedo = true
	_guide_mat.no_depth_test = true
	_guide_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	guide_mi = MeshInstance3D.new()
	guide_mi.name = "WorkbenchDebugGuides"
	guide_mi.mesh = _guide_mesh
	guide_mi.material_override = _guide_mat
	guide_mi.visible = show_guides
	renderer.view.get_world_root().add_child(guide_mi)


func rebuild_guides() -> void:
	if _guide_mesh == null or renderer.view == null:
		return
	_guide_mesh.clear_surfaces()
	if not show_guides or (renderer.monster == null and renderer.player_profile == null):
		return
	_guide_mesh.surface_begin(Mesh.PRIMITIVE_LINES)

	var body_r := renderer.current_body_radius_3d()
	var ground_y := renderer.view.height_at(0.0, 0.0)
	var hit_y := ground_y + renderer.current_hit_height()
	var body_col := Color(
			0.35,
			0.95,
			0.55,
			0.90
	) if (
			renderer.uses_player_mesh()
			or (renderer.monster != null and renderer.monster.unit_kind == MonsterData.UnitKind.FRIEND)
	) else Color(
			1.0,
			0.45,
			0.35,
			0.90
	)
	_draw_ground_circle(body_r, 36, body_col)

	_draw_engage_guide()

	var hit_col := Color(1.0, 0.92, 0.35, 0.95)
	_guide_mesh.surface_set_color(hit_col)
	_guide_mesh.surface_add_vertex(Vector3(0.0, ground_y + 0.03, 0.0))
	_guide_mesh.surface_add_vertex(Vector3(0.0, hit_y, 0.0))
	_guide_mesh.surface_add_vertex(Vector3(-0.35, hit_y, 0.0))
	_guide_mesh.surface_add_vertex(Vector3(0.35, hit_y, 0.0))
	_guide_mesh.surface_add_vertex(Vector3(0.0, hit_y, -0.35))
	_guide_mesh.surface_add_vertex(Vector3(0.0, hit_y, 0.35))

	_draw_height_guide(ground_y, hit_y, body_r)

	_guide_mesh.surface_end()


func _draw_engage_guide() -> void:
	if renderer.monster != null:
		var engage_r := renderer.monster.effective_engage_ring()
		var outer_r := (
				NineRings.ring_visual_outer_radius(engage_r)
				* BattleWorldPresenter.LOGIC_TO_3D_SCALE
		)
		_draw_ground_circle(outer_r, 48, Color(0.40, 0.82, 1.0, 0.72))
		var inner_r := NineRings.ring_inner_radius(engage_r) * BattleWorldPresenter.LOGIC_TO_3D_SCALE
		if inner_r > 0.05:
			_draw_ground_circle(inner_r, 40, Color(0.40, 0.82, 1.0, 0.35))


func _draw_height_guide(ground_y: float, hit_y: float, body_r: float) -> void:
	var top_h := renderer.mesh_top_height()
	if top_h > 0.001:
		var top_y := ground_y + top_h
		var top_col := Color(1.0, 0.34, 0.88, 0.98)
		var r := clampf(body_r * 0.45, 0.28, 0.85)
		_guide_mesh.surface_set_color(top_col)
		if top_y > hit_y:
			_guide_mesh.surface_add_vertex(Vector3(0.0, hit_y, 0.0))
			_guide_mesh.surface_add_vertex(Vector3(0.0, top_y, 0.0))
		var p_n := Vector3(0.0, top_y, -r)
		var p_e := Vector3(r, top_y, 0.0)
		var p_s := Vector3(0.0, top_y, r)
		var p_w := Vector3(-r, top_y, 0.0)
		_guide_mesh.surface_add_vertex(p_n)
		_guide_mesh.surface_add_vertex(p_e)
		_guide_mesh.surface_add_vertex(p_e)
		_guide_mesh.surface_add_vertex(p_s)
		_guide_mesh.surface_add_vertex(p_s)
		_guide_mesh.surface_add_vertex(p_w)
		_guide_mesh.surface_add_vertex(p_w)
		_guide_mesh.surface_add_vertex(p_n)
		_guide_mesh.surface_add_vertex(p_w)
		_guide_mesh.surface_add_vertex(p_e)
		_guide_mesh.surface_add_vertex(p_n)
		_guide_mesh.surface_add_vertex(p_s)


func _draw_ground_circle(radius: float, segs: int, col: Color) -> void:
	_guide_mesh.surface_set_color(col)
	for i in range(segs):
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var x0 := cos(a0) * radius
		var z0 := sin(a0) * radius
		var x1 := cos(a1) * radius
		var z1 := sin(a1) * radius
		_guide_mesh.surface_add_vertex(Vector3(x0, renderer.view.height_at(x0, z0) + 0.04, z0))
		_guide_mesh.surface_add_vertex(Vector3(x1, renderer.view.height_at(x1, z1) + 0.04, z1))


func _nine_ring_color(ring: int) -> Color:
	if ring <= 3:
		return Color(0.32, 0.84, 1.0, 1.0)
	if ring <= 6:
		return Color(1.0, 0.84, 0.34, 1.0)
	return Color(0.96, 0.50, 0.36, 1.0)


func on_nine_rings_draw() -> void:
	if not show_nine_rings or renderer.view == null or nine_rings_overlay == null:
		return
	var vp_sz := renderer.view.get_viewport_size()
	if vp_sz.x < 1 or vp_sz.y < 1:
		return
	var fnt := nine_rings_overlay.get_theme_default_font()
	var segs: int = 64
	var label_ang := PI * 0.25
	var scale_3d := BattleWorldPresenter.LOGIC_TO_3D_SCALE
	var core_r_m := NineRings.core_radius() * scale_3d
	var core_col := Color(0.86, 0.92, 0.96, 0.62)
	var core_pts := PackedVector2Array()
	core_pts.resize(segs + 1)
	for i in range(segs + 1):
		var ang := TAU * float(i) / float(segs)
		var wx := cos(ang) * core_r_m
		var wz := sin(ang) * core_r_m
		var wy := renderer.view.height_at(wx, wz) + 0.05
		core_pts[i] = renderer.view.world_to_screen(Vector3(wx, wy, wz))
	nine_rings_overlay.draw_polyline(core_pts, core_col, 1.3, true)
	if fnt != null:
		var clx := cos(label_ang) * (core_r_m * 0.62)
		var clz := sin(label_ang) * (core_r_m * 0.62)
		var cly := renderer.view.height_at(clx, clz) + 0.05
		var clp := renderer.view.world_to_screen(Vector3(clx, cly, clz))
		var cl_pos := Vector2(clp.x - 24.0, clp.y + 4.0)
		nine_rings_overlay.draw_string_outline(
				fnt, cl_pos, "模型圈", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 10, 3, Color(0.04, 0.06, 0.09, 0.92)
		)
		nine_rings_overlay.draw_string(
				fnt, cl_pos, "模型圈", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 10, Color(0.86, 0.92, 0.96, 0.78)
		)
	_draw_ring_boundaries(scale_3d, segs)
	_draw_ring_labels(fnt, scale_3d, label_ang)


func _draw_ring_boundaries(scale_3d: float, segs: int) -> void:
	for r in range(1, NineRings.RING_COUNT):
		var rad_m := NineRings.ring_outer_radius(r) * scale_3d
		var base_col := _nine_ring_color(r)
		var is_tier_edge := (r == 3 or r == 6 or r == 8)
		var line_col := Color(base_col.r, base_col.g, base_col.b, 0.78 if is_tier_edge else 0.42)
		var line_w := 1.8 if is_tier_edge else 1.1
		var pts := PackedVector2Array()
		pts.resize(segs + 1)
		for i in range(segs + 1):
			var ang := TAU * float(i) / float(segs)
			var wx := cos(ang) * rad_m
			var wz := sin(ang) * rad_m
			pts[i] = renderer.view.world_to_screen(Vector3(wx, renderer.view.height_at(wx, wz) + 0.05, wz))
		nine_rings_overlay.draw_polyline(pts, line_col, line_w, true)


func _draw_ring_labels(fnt: Font, scale_3d: float, label_ang: float) -> void:
	if fnt != null:
		var ring_w_m := NineRings.ring_width() * scale_3d
		for r in range(1, NineRings.RING_COUNT + 1):
			var base_col := _nine_ring_color(r)
			var is_tier_end := (r == 3 or r == 6 or r == 9)
			var label_r := NineRings.ring_inner_radius(r) * scale_3d + 0.5 * ring_w_m
			var lx := cos(label_ang) * label_r
			var lz := sin(label_ang) * label_r
			var lp := renderer.view.world_to_screen(Vector3(lx, renderer.view.height_at(lx, lz) + 0.05, lz))
			var label_pos := Vector2(lp.x - 24.0, lp.y + 4.0)
			var ring_lbl := NineRings.ring_name(r)
			nine_rings_overlay.draw_string_outline(
					fnt, label_pos, ring_lbl, HORIZONTAL_ALIGNMENT_CENTER, 48.0, 11, 3,
					Color(0.04, 0.06, 0.09, 0.92)
			)
			nine_rings_overlay.draw_string(
					fnt, label_pos, ring_lbl, HORIZONTAL_ALIGNMENT_CENTER, 48.0, 11,
					Color(base_col.r, base_col.g, base_col.b, 0.95 if is_tier_end else 0.80)
			)
