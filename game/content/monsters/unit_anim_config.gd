@tool
class_name UnitAnimConfig
extends Resource

const LUT_WIDTH: int = 64
const LUT_HEIGHT: int = 4
const ZERO_PIXEL := Color(0.0, 0.0, 0.0, 0.0)

static var _default_lut_config: UnitAnimConfig

@export_group("节奏（CPU）")
## 移动速度换算为动作相位的倍率
@export_range(0.5, 10.0, 0.05) var move_phase_scale: float = 3.8
## 跳跃同步位移（史莱姆类开启：腾空快、落地蓄力慢，停步时走完当前跳跃再落地）
@export var hop_move_sync: bool = false
## 攻击动作播放速率（越大挥击/扑咬越快）
@export_range(0.4, 6.0, 0.05) var attack_speed: float = 1.95
## 攻击伤害判定的归一化时机（0=起手，1=收招）
@export_range(0.1, 0.9, 0.01) var attack_impact_u: float = 0.52
## 受击闪白每秒衰减速率
@export_range(1.0, 15.0, 0.1) var flash_decay: float = 5.0

@export_group("变形（GPU Shader）")
## 移动摆动/游动幅度倍率
@export_range(0.0, 3.0, 0.05) var move_amp: float = 1.0
## 移动波形频率倍率（如蛇身波浪密疏）
@export_range(0.2, 3.0, 0.05) var move_freq: float = 1.0
## 待机呼吸与摇摆幅度倍率
@export_range(0.0, 3.0, 0.05) var idle_sway: float = 1.0
## 攻击蓄力阶段结束点（0..attack_strike）
@export_range(0.1, 0.6, 0.01) var attack_windup: float = 0.40:
	set(value):
		if not is_equal_approx(attack_windup, value):
			attack_windup = value
			_mark_lut_dirty()
## 攻击爆发前扑结束点（attack_windup..0.95）
@export_range(0.3, 0.95, 0.01) var attack_strike: float = 0.65:
	set(value):
		if not is_equal_approx(attack_strike, value):
			attack_strike = value
			_mark_lut_dirty()
## 攻击前扑/挥击幅度倍率
@export_range(0.0, 3.0, 0.05) var attack_lunge: float = 1.0
## 受击闪光颜色
@export var flash_color: Color = Color(1.0, 0.8, 0.55, 1.0)
## 受击闪光自发光强度
@export_range(0.0, 2.5, 0.05) var flash_intensity: float = 0.55

@export_group("动画曲线（Curve）")
## 攻击挥臂弧度曲线（横轴 0..1 = 攻击进度，空则按 windup/strike 自动生成）
@export var attack_arm_curve: Curve = null:
	set(value):
		if attack_arm_curve != value:
			attack_arm_curve = _bind_curve(attack_arm_curve, value)
## 攻击躯干扭转弧度曲线（横轴 0..1 = 攻击进度）
@export var attack_twist_curve: Curve = null:
	set(value):
		if attack_twist_curve != value:
			attack_twist_curve = _bind_curve(attack_twist_curve, value)
## 攻击前冲位移曲线（横轴 0..1 = 攻击进度）
@export var attack_lunge_curve: Curve = null:
	set(value):
		if attack_lunge_curve != value:
			attack_lunge_curve = _bind_curve(attack_lunge_curve, value)
## 攻击扑跃高度/冲刺曲线（史莱姆/四足/虫类，横轴 0..1 = 攻击进度）
@export var attack_pounce_curve: Curve = null:
	set(value):
		if attack_pounce_curve != value:
			attack_pounce_curve = _bind_curve(attack_pounce_curve, value)
## 移动跳跃高度曲线（横轴 0..1 = 单周相位，同步 CPU 移速与史莱姆离地高度）
@export var move_hop_curve: Curve = null:
	set(value):
		if move_hop_curve != value:
			move_hop_curve = _bind_curve(move_hop_curve, value)
## 移动挤压拉伸曲线（史莱姆纵轴缩放偏移，横轴 0..1 = 单周相位）
@export var move_squash_curve: Curve = null:
	set(value):
		if move_squash_curve != value:
			move_squash_curve = _bind_curve(move_squash_curve, value)
## 移动摆臂/迈腿/振翅曲线（横轴 0..1 = 单周相位）
@export var move_stride_curve: Curve = null:
	set(value):
		if move_stride_curve != value:
			move_stride_curve = _bind_curve(move_stride_curve, value)
## 移动上下起伏曲线（人形/四足，横轴 0..1 = 单周相位）
@export var move_bob_curve: Curve = null:
	set(value):
		if move_bob_curve != value:
			move_bob_curve = _bind_curve(move_bob_curve, value)
## 待机呼吸/摇摆曲线（横轴 0..1 = 单周相位）
@export var idle_breath_curve: Curve = null:
	set(value):
		if idle_breath_curve != value:
			idle_breath_curve = _bind_curve(idle_breath_curve, value)
## 受击挤压后仰曲线（横轴 0..1 = 受击闪光剩余量）
@export var hit_recoil_curve: Curve = null:
	set(value):
		if hit_recoil_curve != value:
			hit_recoil_curve = _bind_curve(hit_recoil_curve, value)
## 受击闪光强度映射曲线（横轴 0..1 = 受击闪光剩余量）
@export var flash_curve: Curve = null:
	set(value):
		if flash_curve != value:
			flash_curve = _bind_curve(flash_curve, value)
## 移动混合平滑曲线（横轴 0..1 = 线性混合系数）
@export var move_blend_curve: Curve = null:
	set(value):
		if move_blend_curve != value:
			move_blend_curve = _bind_curve(move_blend_curve, value)

var _lut_image: Image
var _lut_texture: ImageTexture
var _lut_dirty: bool = true


static func get_default_lut_texture() -> ImageTexture:
	if _default_lut_config == null:
		_default_lut_config = UnitAnimConfig.new()
	return _default_lut_config.get_lut_texture()


static func _eval_default_attack(u: float, wu: float, st: float) -> Vector3:
	if u < wu:
		var wu_t := u / wu
		var ew := wu_t * wu_t * (3.0 - 2.0 * wu_t)
		return Vector3(-2.15 * ew, -0.40 * ew, -0.08 * ew)
	if u < st:
		var st_t := (u - wu) / (st - wu)
		var ew := 1.0 - pow(1.0 - st_t, 3.0)
		return Vector3(
				lerpf(-2.15, 0.80, ew),
				lerpf(-0.40, 0.50, ew),
				lerpf(-0.08, 0.22, ew)
		)
	var rec_t := (u - st) / maxf(1.0 - st, 0.05)
	return Vector3(
			lerpf(0.80, 0.0, rec_t),
			lerpf(0.50, 0.0, rec_t),
			lerpf(0.22, 0.0, rec_t)
	)


static func _build_piecewise_curve(min_v: float, max_v: float, pts: Array[Vector2]) -> Curve:
	var c := Curve.new()
	c.min_value = min_v
	c.max_value = max_v
	for pt in pts:
		c.add_point(pt)
	return c


static func _build_linear_curve(min_v: float, max_v: float, pts: Array[Vector2]) -> Curve:
	var c := Curve.new()
	c.min_value = min_v
	c.max_value = max_v
	for pt in pts:
		c.add_point(pt, 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	return c


static func _build_smoothstep_curve() -> Curve:
	var c := Curve.new()
	c.min_value = 0.0
	c.max_value = 1.0
	c.add_point(Vector2(0.0, 0.0), 0.0, 0.0, Curve.TANGENT_FREE, Curve.TANGENT_FREE)
	c.add_point(Vector2(1.0, 1.0), 0.0, 0.0, Curve.TANGENT_FREE, Curve.TANGENT_FREE)
	return c


static func _sample_fn_to_curve(min_v: float, max_v: float, count: int, fn: Callable) -> Curve:
	var c := Curve.new()
	c.min_value = min_v
	c.max_value = max_v
	var denom := float(maxi(count - 1, 1))
	for i in count:
		var u := float(i) / denom
		c.add_point(Vector2(u, float(fn.call(u))))
	return c


func get_lut_texture() -> ImageTexture:
	if _lut_image == null:
		_lut_image = Image.create(LUT_WIDTH, LUT_HEIGHT, false, Image.FORMAT_RGBAF)
		_lut_dirty = true
	if _lut_dirty or _lut_texture == null:
		_bake_lut_into(_lut_image)
		if _lut_texture == null:
			_lut_texture = ImageTexture.create_from_image(_lut_image)
		else:
			_lut_texture.update(_lut_image)
		_lut_dirty = false
	return _lut_texture


func get_lut_image() -> Image:
	get_lut_texture()
	return _lut_image


func apply_to_material(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	var windup := clampf(attack_windup, 0.05, 0.8)
	var strike := clampf(attack_strike, windup + 0.05, 0.98)
	mat.set_shader_parameter("u_anim_move", Vector3(move_amp, move_freq, idle_sway))
	mat.set_shader_parameter("u_anim_atk", Vector3(windup, strike, attack_lunge))
	mat.set_shader_parameter(
			"u_flash_style",
			Vector4(flash_color.r, flash_color.g, flash_color.b, flash_intensity)
	)
	mat.set_shader_parameter("u_anim_lut", get_lut_texture())


func sample_hop(phase: float) -> float:
	var u := fposmod(phase, TAU) / TAU
	if move_hop_curve != null:
		return clampf(move_hop_curve.sample_baked(u), 0.0, 2.0)
	return absf(sin(u * PI))


func sample_flash(flash_u: float) -> float:
	var u := clampf(flash_u, 0.0, 1.0)
	if flash_curve != null:
		return maxf(flash_curve.sample_baked(u), 0.0)
	return u


func custom_curve_count() -> int:
	var count: int = 0
	for c in _all_curves():
		if c != null:
			count += 1
	return count


func populate_default_curves() -> void:
	_populate_attack_curves()
	if move_hop_curve == null:
		move_hop_curve = _sample_fn_to_curve(0.0, 1.0, 9, func(u: float) -> float:
			return absf(sin(u * PI))
		)
	if move_squash_curve == null:
		move_squash_curve = _sample_fn_to_curve(-0.25, 0.35, 9, func(u: float) -> float:
			return (absf(sin(u * PI)) - 0.35) * 0.34
		)
	if move_stride_curve == null:
		move_stride_curve = _sample_fn_to_curve(-1.0, 1.0, 13, func(u: float) -> float:
			return sin(u * TAU)
		)
	if move_bob_curve == null:
		move_bob_curve = _sample_fn_to_curve(0.0, 1.0, 13, func(u: float) -> float:
			return absf(sin(u * TAU))
		)
	if idle_breath_curve == null:
		idle_breath_curve = _sample_fn_to_curve(-1.0, 1.0, 13, func(u: float) -> float:
			return sin(u * TAU)
		)
	if hit_recoil_curve == null:
		hit_recoil_curve = _sample_fn_to_curve(0.0, 1.0, 9, func(u: float) -> float:
			return sin(u * PI)
		)
	if flash_curve == null:
		flash_curve = _build_linear_curve(0.0, 1.0, [
			Vector2(0.0, 0.0),
			Vector2(1.0, 1.0),
		])
	if move_blend_curve == null:
		move_blend_curve = _build_smoothstep_curve()
	_mark_lut_dirty()
	emit_changed()


func _populate_attack_curves() -> void:
	var wu := clampf(attack_windup, 0.05, 0.8)
	var st := clampf(attack_strike, wu + 0.05, 0.98)
	if attack_arm_curve == null:
		attack_arm_curve = _build_piecewise_curve(-2.5, 1.2, [
			Vector2(0.0, 0.0),
			Vector2(wu, -2.15),
			Vector2(st, 0.80),
			Vector2(1.0, 0.0),
		])
	if attack_twist_curve == null:
		attack_twist_curve = _build_piecewise_curve(-0.8, 0.8, [
			Vector2(0.0, 0.0),
			Vector2(wu, -0.40),
			Vector2(st, 0.50),
			Vector2(1.0, 0.0),
		])
	if attack_lunge_curve == null:
		attack_lunge_curve = _build_piecewise_curve(-0.3, 0.4, [
			Vector2(0.0, 0.0),
			Vector2(wu, -0.08),
			Vector2(st, 0.22),
			Vector2(1.0, 0.0),
		])
	if attack_pounce_curve == null:
		attack_pounce_curve = _sample_fn_to_curve(0.0, 1.0, 9, func(u: float) -> float:
			return sin(u * PI)
		)


func clear_custom_curves() -> void:
	attack_arm_curve = null
	attack_twist_curve = null
	attack_lunge_curve = null
	attack_pounce_curve = null
	move_hop_curve = null
	move_squash_curve = null
	move_stride_curve = null
	move_bob_curve = null
	idle_breath_curve = null
	hit_recoil_curve = null
	flash_curve = null
	move_blend_curve = null
	_mark_lut_dirty()
	emit_changed()


func _all_curves() -> Array[Curve]:
	return [
		attack_arm_curve,
		attack_twist_curve,
		attack_lunge_curve,
		attack_pounce_curve,
		move_hop_curve,
		move_squash_curve,
		move_stride_curve,
		move_bob_curve,
		idle_breath_curve,
		hit_recoil_curve,
		flash_curve,
		move_blend_curve,
	]


func _bind_curve(old_curve: Curve, new_curve: Curve) -> Curve:
	if old_curve != null and old_curve.changed.is_connected(_on_curve_changed):
		old_curve.changed.disconnect(_on_curve_changed)
	if new_curve != null and not new_curve.changed.is_connected(_on_curve_changed):
		new_curve.changed.connect(_on_curve_changed)
	_mark_lut_dirty()
	return new_curve


func _on_curve_changed() -> void:
	_mark_lut_dirty()
	emit_changed()


func _mark_lut_dirty() -> void:
	_lut_dirty = true


func _bake_lut_into(img: Image) -> void:
	var wu := clampf(attack_windup, 0.05, 0.8)
	var st := clampf(attack_strike, wu + 0.05, 0.98)
	var denom := float(LUT_WIDTH - 1)
	for x in LUT_WIDTH:
		var u := float(x) / denom
		_bake_attack_sample(img, x, u, wu, st)

		_bake_move_sample(img, x, u)

		var breath := idle_breath_curve.sample_baked(u) if idle_breath_curve != null else sin(u * TAU)
		var recoil := hit_recoil_curve.sample_baked(u) if hit_recoil_curve != null else sin(u * PI)
		var fl := flash_curve.sample_baked(u) if flash_curve != null else u
		var blend := (
				move_blend_curve.sample_baked(u)
				if move_blend_curve != null
				else (u * u * (3.0 - 2.0 * u))
		)
		img.set_pixel(x, 2, Color(breath, recoil, fl, blend))
		img.set_pixel(x, 3, ZERO_PIXEL)


func _bake_attack_sample(img: Image, x: int, u: float, wu: float, st: float) -> void:
	var def_atk := _eval_default_attack(u, wu, st)
	var atk_arm := attack_arm_curve.sample_baked(u) if attack_arm_curve != null else def_atk.x
	var atk_twist := attack_twist_curve.sample_baked(u) if attack_twist_curve != null else def_atk.y
	var atk_lunge := attack_lunge_curve.sample_baked(u) if attack_lunge_curve != null else def_atk.z
	var atk_pounce := (
			attack_pounce_curve.sample_baked(u)
			if attack_pounce_curve != null
			else sin(u * PI)
	)
	img.set_pixel(x, 0, Color(atk_arm, atk_twist, atk_lunge, atk_pounce))


func _bake_move_sample(img: Image, x: int, u: float) -> void:
	var hop := move_hop_curve.sample_baked(u) if move_hop_curve != null else absf(sin(u * PI))
	var squash := (
			move_squash_curve.sample_baked(u)
			if move_squash_curve != null
			else (absf(sin(u * PI)) - 0.35) * 0.34
	)
	var stride := move_stride_curve.sample_baked(u) if move_stride_curve != null else sin(u * TAU)
	var bob := move_bob_curve.sample_baked(u) if move_bob_curve != null else absf(sin(u * TAU))
	img.set_pixel(x, 1, Color(hop, squash, stride, bob))
