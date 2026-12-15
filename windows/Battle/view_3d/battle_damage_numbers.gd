class_name BattleDamageNumbers
extends RefCounted

enum Kind {
	NORMAL = 0,
	CRIT = 1,
	BURN = 2,
	POISON = 3,
	HEAL = 4,
	SHIELD = 5,
	PLAYER_HURT = 6,
}

const CAPACITY: int = 128
const MAX_SPAWN_PER_FRAME: int = 16
const MERGE_WINDOW_SECONDS: float = 0.18
const GRAVITY: float = 4.6
const GLYPH_W: int = 7
const GLYPH_H: int = 9
const GLYPH_ADVANCE: int = 6
const GLYPH_PLUS: int = 10
const GLYPH_MINUS: int = 11
const GLYPH_BANG: int = 12
const OUTLINE_OFFSETS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]

const COL_OUTLINE := Color(0.05, 0.05, 0.08, 0.94)

const KIND_COLORS: Array[Color] = [
	GameColors.DAMAGE,
	GameColors.CRIT,
	GameColors.BURN,
	GameColors.POISON,
	GameColors.HEAL,
	GameColors.SHIELD,
	GameColors.DAMAGE,
]

const KIND_SCALES: PackedFloat32Array = [1.0, 1.35, 0.85, 0.85, 0.95, 0.95, 1.15]
const KIND_DURATIONS: PackedFloat32Array = [0.68, 0.92, 0.62, 0.62, 0.72, 0.70, 0.82]

const GLYPH_ROWS: Array[Array] = [
	["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
	["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
	["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
	["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
	["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
	["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
	["01110", "10000", "11110", "10001", "10001", "10001", "01110"],
	["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
	["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
	["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
	["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
	["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
	["00100", "00100", "00100", "00100", "00100", "00000", "00100"],
]

static var _atlas: Texture2D
static var _glyph_rects: Array[Rect2] = []

var _active: PackedByteArray = PackedByteArray()
var _pos: PackedVector3Array = PackedVector3Array()
var _vel: PackedVector3Array = PackedVector3Array()
var _age: PackedFloat32Array = PackedFloat32Array()
var _dur: PackedFloat32Array = PackedFloat32Array()
var _amount: PackedInt32Array = PackedInt32Array()
var _kind: PackedByteArray = PackedByteArray()
var _colors := PackedColorArray()
var _unit_id: PackedInt64Array = PackedInt64Array()
var _pop: PackedFloat32Array = PackedFloat32Array()
var _digit_buf: PackedInt32Array = PackedInt32Array()

var _active_count: int = 0
var _spawn_frame: int = -1
var _spawned_this_frame: int = 0
var _jitter_seq: int = 0


static func _ensure_atlas() -> void:
	if _atlas != null:
		return
	var glyph_count := GLYPH_ROWS.size()
	var img := Image.create(glyph_count * GLYPH_W, GLYPH_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_glyph_rects.clear()

	for g in glyph_count:
		var ox := g * GLYPH_W
		_stamp_glyph(img, ox, GLYPH_ROWS[g] as Array)
		_glyph_rects.append(Rect2(float(ox), 0.0, float(GLYPH_W), float(GLYPH_H)))

	_atlas = ImageTexture.create_from_image(img)


static func _stamp_glyph(img: Image, ox: int, rows: Array) -> void:
	var points: Array[Vector2i] = []
	for y in 7:
		var line := String(rows[y])
		for x in 5:
			if line[x] == "1":
				points.append(Vector2i(ox + x + 1, y + 1))
	for pt in points:
		for off in OUTLINE_OFFSETS:
			img.set_pixel(pt.x + off.x, pt.y + off.y, COL_OUTLINE)
	for pt in points:
		img.set_pixel(pt.x, pt.y, Color.WHITE)


func _init() -> void:
	_active.resize(CAPACITY)
	_pos.resize(CAPACITY)
	_vel.resize(CAPACITY)
	_age.resize(CAPACITY)
	_dur.resize(CAPACITY)
	_amount.resize(CAPACITY)
	_kind.resize(CAPACITY)
	_colors.resize(CAPACITY)
	_unit_id.resize(CAPACITY)
	_pop.resize(CAPACITY)
	_digit_buf.resize(16)
	clear()


func clear() -> void:
	_active.fill(0)
	_active_count = 0
	_spawn_frame = -1
	_spawned_this_frame = 0


func active_count() -> int:
	return _active_count


func amount_at(index: int) -> int:
	if index < 0 or index >= CAPACITY or _active[index] == 0:
		return 0
	return _amount[index]


func spawn(
		world_pos: Vector3,
		raw_amount: float,
		kind: Kind,
		unit_id: int = 0,
		tint: Color = Color.TRANSPARENT
) -> int:
	var val := int(roundf(raw_amount))
	if val <= 0:
		return -1

	var kind_i := int(kind)
	var merged := _merge_periodic_number(kind, unit_id, val, world_pos)
	if merged >= 0:
		return merged


	var is_high := kind == Kind.CRIT or kind == Kind.PLAYER_HURT
	if not _reserve_spawn(is_high):
		return -1

	var slot := _acquire_slot(is_high)
	if slot < 0:
		return -1

	_jitter_seq += 1
	var jx := (float((_jitter_seq * 37) % 100) / 100.0 - 0.5) * 0.55
	var jz := (float((_jitter_seq * 53) % 100) / 100.0 - 0.5) * 0.35
	var vy := 2.45 if kind == Kind.CRIT else 1.85

	if _active[slot] == 0:
		_active_count += 1
	_active[slot] = 1
	_pos[slot] = world_pos + Vector3(jx, 0.0, jz)
	_vel[slot] = Vector3(jx * 1.1, vy, jz * 0.6)
	_age[slot] = 0.0
	_dur[slot] = KIND_DURATIONS[kind_i]
	_amount[slot] = val
	_kind[slot] = kind_i
	_colors[slot] = tint if tint.a > 0.0 else KIND_COLORS[kind_i]
	_unit_id[slot] = unit_id
	_pop[slot] = 1.0
	return slot


func _merge_periodic_number(kind: Kind, unit_id: int, val: int, world_pos: Vector3) -> int:
	var kind_i := int(kind)
	if (kind == Kind.BURN or kind == Kind.POISON) and unit_id != 0:
		return _try_merge_dot(unit_id, kind_i, val, world_pos)
	return -1


func _reserve_spawn(is_high: bool) -> bool:
	var frame := Engine.get_physics_frames()
	if frame != _spawn_frame:
		_spawn_frame = frame
		_spawned_this_frame = 0
	if not is_high and _spawned_this_frame >= MAX_SPAWN_PER_FRAME:
		return false
	_spawned_this_frame += 1
	return true


func step(dt: float) -> void:
	if _active_count == 0 or dt <= 0.0:
		return
	for i in CAPACITY:
		if _active[i] == 0:
			continue
		var next_age := _age[i] + dt
		if next_age >= _dur[i]:
			_active[i] = 0
			_active_count -= 1
			continue
		_age[i] = next_age
		var v := _vel[i]
		v.y -= GRAVITY * dt
		_vel[i] = v
		_pos[i] = _pos[i] + v * dt
		if _pop[i] > 0.0:
			_pop[i] = maxf(0.0, _pop[i] - dt * 11.0)


func draw(canvas: CanvasItem, world_to_screen: Callable, ui_scale: float) -> void:
	if _active_count == 0 or canvas == null or not world_to_screen.is_valid():
		return
	_ensure_atlas()
	if _atlas == null:
		return

	var base_px := maxf(1.0, roundf(ui_scale * 0.65))
	for i in CAPACITY:
		if _active[i] == 0:
			continue
		var sp: Vector2 = world_to_screen.call(_pos[i])
		var kind_i := _kind[i]
		var t := _age[i] / maxf(_dur[i], 0.001)
		var alpha := 1.0 if t < 0.65 else clampf(1.0 - (t - 0.65) / 0.35, 0.0, 1.0)
		if alpha <= 0.01:
			continue

		var scale := base_px * KIND_SCALES[kind_i] * (1.0 + _pop[i] * 0.32)
		var count := _encode_glyphs(_amount[i], kind_i)
		var total_w := (float(count - 1) * float(GLYPH_ADVANCE) + float(GLYPH_W)) * scale
		var draw_h := float(GLYPH_H) * scale
		var x := roundf(sp.x - total_w * 0.5)
		var y := roundf(sp.y - draw_h * 0.5)
		var col := _colors[i]
		col.a = alpha
		var step_x := float(GLYPH_ADVANCE) * scale
		var draw_w := float(GLYPH_W) * scale

		for g_idx in count:
			var glyph := _digit_buf[g_idx]
			canvas.draw_texture_rect_region(
					_atlas,
					Rect2(x + float(g_idx) * step_x, y, draw_w, draw_h),
					_glyph_rects[glyph],
					col
			)


func _try_merge_dot(unit_id: int, kind_i: int, add_val: int, world_pos: Vector3) -> int:
	for i in CAPACITY:
		if _active[i] == 0:
			continue
		if _unit_id[i] == unit_id and _kind[i] == kind_i and _age[i] <= MERGE_WINDOW_SECONDS:
			_amount[i] += add_val
			_age[i] = minf(_age[i], 0.06)
			_pos[i] = world_pos
			_vel[i].y = maxf(_vel[i].y, 1.5)
			_pop[i] = 0.8
			return i
	return -1


func _acquire_slot(allow_replace_low: bool) -> int:
	for i in CAPACITY:
		if _active[i] == 0:
			return i

	var oldest_low: int = -1
	var oldest_low_age: float = -1.0
	var oldest_any: int = -1
	var oldest_any_age: float = -1.0
	for i in CAPACITY:
		var a := _age[i]
		if a > oldest_any_age:
			oldest_any_age = a
			oldest_any = i
		var k := _kind[i]
		if k != int(Kind.CRIT) and k != int(Kind.PLAYER_HURT) and a > oldest_low_age:
			oldest_low_age = a
			oldest_low = i

	if oldest_low >= 0:
		return oldest_low
	return oldest_any if allow_replace_low else -1


func _encode_glyphs(val: int, kind_i: int) -> int:
	var n: int = 0
	if kind_i == int(Kind.HEAL) or kind_i == int(Kind.SHIELD):
		_digit_buf[n] = GLYPH_PLUS
		n += 1
	elif kind_i == int(Kind.PLAYER_HURT):
		_digit_buf[n] = GLYPH_MINUS
		n += 1

	var start := n
	var num := maxi(val, 0)
	if num == 0:
		_digit_buf[n] = 0
		n += 1
	else:
		while num > 0 and n < 14:
			_digit_buf[n] = num % 10
			num = floori(float(num) / 10.0)
			n += 1
		var left := start
		var right := n - 1
		while left < right:
			var tmp := _digit_buf[left]
			_digit_buf[left] = _digit_buf[right]
			_digit_buf[right] = tmp
			left += 1
			right -= 1

	if kind_i == int(Kind.CRIT) and n < 15:
		_digit_buf[n] = GLYPH_BANG
		n += 1
	return n
