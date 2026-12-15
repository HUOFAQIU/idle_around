class_name FxLootPool
extends RefCounted

const INITIAL_LOOT_BEAMS := 24

var _rings: FxRingsPool
var _beams_mm: MultiMesh
var _beams_buf := PackedFloat32Array()
var _beams: Array[Dictionary] = []
var _orbs: Array[Dictionary] = []


func init(owner: Node3D, rings: FxRingsPool) -> void:
	_rings = rings
	var beam_box := BoxMesh.new()
	beam_box.size = Vector3(0.16, 1.0, 0.16)
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.vertex_color_use_as_albedo = true
	bmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_beams_mm = FxPoolUtil.create_mm_pool(owner, beam_box, INITIAL_LOOT_BEAMS, bmat, false)
	_beams_buf.resize(INITIAL_LOOT_BEAMS * 16)


func clear() -> void:
	_beams.clear()
	_orbs.clear()
	if _beams_mm != null:
		_beams_mm.visible_instance_count = 0


func spawn_drop(
		pos: Vector3,
		target_pos: Vector3,
		col: Color,
		importance: int,
		particles: FxParticlesPool
) -> void:
	var beam_h := 4.6 if importance >= 2 else (3.4 if importance == 1 else 2.2)
	var beam_dur := 1.05 if importance >= 2 else (0.82 if importance == 1 else 0.60)
	var beam_w := 1.45 if importance >= 2 else (1.15 if importance == 1 else 0.85)
	_beams.append({
		"p": pos,
		"h": beam_h,
		"w": beam_w,
		"col": col,
		"t": 0.0,
		"dur": beam_dur,
	})
	var ring_r := 1.75 if importance >= 2 else (1.30 if importance == 1 else 0.95)
	_rings.spawn(pos, col, Vector2(ring_r, 0.14), beam_dur * 0.55, 0.08)
	_spawn_orbs(pos, target_pos, col, importance)
	if importance >= 1:
		particles.spawn_status_particles(pos + Vector3(0.0, 0.5, 0.0), 4 + importance * 2, col, 2.4)


func _spawn_orbs(pos: Vector3, target_pos: Vector3, col: Color, importance: int) -> void:
	var orb_count := 2 if importance >= 2 else 1
	for k in orb_count:
		var spread := Vector3(randf_range(-0.45, 0.45), 0.35 + float(k) * 0.20, randf_range(-0.45, 0.45))
		_orbs.append({
			"start": pos + spread,
			"peak": pos + spread + Vector3(0.0, 1.15 + float(importance) * 0.25, 0.0),
			"target": target_pos + Vector3(0.0, 1.15, 0.0),
			"col": col,
			"sz": 2.35 if importance >= 2 else (1.90 if importance == 1 else 1.50),
			"t": 0.0,
			"dur": 0.62 + float(k) * 0.12,
		})


func step_orbs(dt: float, sc: int, particles: FxParticlesPool) -> int:
	for i in range(_orbs.size() - 1, -1, -1):
		var orb := _orbs[i]
		orb["t"] = float(orb["t"]) + dt
		var dur := float(orb["dur"])
		if float(orb["t"]) >= dur:
			_orbs.remove_at(i)
			continue
		var u := clampf(float(orb["t"]) / dur, 0.0, 1.0)
		var p0: Vector3 = orb["start"]
		var p1: Vector3 = orb["peak"]
		var p2: Vector3 = orb["target"]
		var p: Vector3
		if u < 0.35:
			var a := 1.0 - pow(1.0 - (u / 0.35), 2.0)
			p = p0.lerp(p1, a)
		else:
			var b := pow((u - 0.35) / 0.65, 2.2)
			p = p1.lerp(p2, b)
		var pulse := 1.0 - 0.45 * maxf(u - 0.72, 0.0) / 0.28
		sc = particles.write_spark(sc, p, float(orb["sz"]) * pulse, orb["col"] as Color, pulse)
	return sc


func step_beams(dt: float) -> void:
	if _beams_mm == null:
		return
	_beams_buf = FxPoolUtil.ensure_mm_capacity(_beams_mm, _beams_buf, _beams.size(), 16)
	var bc: int = 0
	for i in range(_beams.size() - 1, -1, -1):
		var bm := _beams[i]
		bm["t"] = float(bm["t"]) + dt
		var dur := float(bm["dur"])
		if float(bm["t"]) >= dur:
			_beams.remove_at(i)
			continue
		var u := clampf(float(bm["t"]) / dur, 0.0, 1.0)
		var fade := clampf(u / 0.12, 0.0, 1.0) * (1.0 - u)
		var h := float(bm["h"]) * (0.45 + 0.55 * clampf(u / 0.18, 0.0, 1.0))
		var w := float(bm["w"]) * (0.35 + 0.65 * (1.0 - u))
		var p: Vector3 = bm["p"]
		var off := bc * 16
		_beams_buf[off] = w
		_beams_buf[off + 1] = 0.0
		_beams_buf[off + 2] = 0.0
		_beams_buf[off + 3] = p.x
		_beams_buf[off + 4] = 0.0
		_beams_buf[off + 5] = h
		_beams_buf[off + 6] = 0.0
		_beams_buf[off + 7] = p.y + h * 0.5
		_beams_buf[off + 8] = 0.0
		_beams_buf[off + 9] = 0.0
		_beams_buf[off + 10] = w
		_beams_buf[off + 11] = p.z
		var col: Color = bm["col"]
		_beams_buf[off + 12] = col.r * fade
		_beams_buf[off + 13] = col.g * fade
		_beams_buf[off + 14] = col.b * fade
		_beams_buf[off + 15] = fade * 0.82
		bc += 1
	_beams_mm.visible_instance_count = bc
	if bc > 0:
		_beams_mm.buffer = _beams_buf
