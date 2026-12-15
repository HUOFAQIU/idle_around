extends ScenarioCase


func case_name() -> StringName:
	return &"unit_anim_curves"


func run(ctx: ScenarioContext) -> void:
	var def_tex := UnitAnimConfig.get_default_lut_texture()
	ctx.check(def_tex != null, "默认动画 LUT 纹理成功创建")
	if def_tex == null:
		return
	var def_img := def_tex.get_image()
	ctx.check(def_img != null, "默认动画 LUT 可读取 Image")
	if def_img == null:
		return
	ctx.equal(def_img.get_width(), UnitAnimConfig.LUT_WIDTH, "LUT 宽度为 64")
	ctx.equal(def_img.get_height(), UnitAnimConfig.LUT_HEIGHT, "LUT 高度为 4")
	ctx.equal(def_img.get_format(), Image.FORMAT_RGBAF, "LUT 格式为 RGBAF")

	var denom := float(UnitAnimConfig.LUT_WIDTH - 1)
	var def_cfg := UnitAnimConfig.new()
	var x_wu := roundi(def_cfg.attack_windup * denom)
	var x_st := roundi(def_cfg.attack_strike * denom)
	var x_mid: int = 32
	var x_end := UnitAnimConfig.LUT_WIDTH - 1

	var p_atk_0 := def_img.get_pixel(0, 0)
	ctx.near(p_atk_0.r, 0.0, 0.001, "默认攻击起点挥臂角为 0")
	ctx.near(p_atk_0.a, 0.0, 0.001, "默认攻击起点扑跃为 0")

	var u_wu := float(x_wu) / denom
	var p_atk_wu := def_img.get_pixel(x_wu, 0)
	ctx.check(p_atk_wu.r < -1.8, "默认攻击蓄力点后拉挥臂为负大角")
	ctx.near(p_atk_wu.a, sin(u_wu * PI), 0.01, "默认攻击扑跃匹配 sin(u*PI)")

	var u_st := float(x_st) / denom
	var p_atk_st := def_img.get_pixel(x_st, 0)
	ctx.check(p_atk_st.r > 0.5, "默认攻击爆发点前挥为正角")
	ctx.near(p_atk_st.b, 0.22, 0.06, "默认攻击爆发点前冲接近 0.22")
	ctx.near(p_atk_st.a, sin(u_st * PI), 0.01, "默认攻击爆发点扑跃匹配 sin(u*PI)")

	var p_atk_end := def_img.get_pixel(x_end, 0)
	ctx.near(p_atk_end.r, 0.0, 0.001, "默认攻击收招终点挥臂归零")
	ctx.near(p_atk_end.g, 0.0, 0.001, "默认攻击收招终点扭转归零")
	ctx.near(p_atk_end.b, 0.0, 0.001, "默认攻击收招终点前冲归零")

	var u_mid := float(x_mid) / denom
	var p_loco_0 := def_img.get_pixel(0, 1)
	ctx.near(p_loco_0.r, 0.0, 0.001, "默认移动跳跃起点为 0")
	ctx.near(p_loco_0.g, -0.35 * 0.34, 0.002, "默认移动落地压扁偏移匹配公式")
	ctx.near(p_loco_0.b, 0.0, 0.001, "默认移动摆臂起点为 0")

	var p_loco_mid := def_img.get_pixel(x_mid, 1)
	ctx.near(p_loco_mid.r, absf(sin(u_mid * PI)), 0.002, "默认移动跳跃中点匹配 sin(u*PI)")
	ctx.near(p_loco_mid.g, (absf(sin(u_mid * PI)) - 0.35) * 0.34, 0.002, "默认移动拉伸中点匹配公式")
	ctx.near(p_loco_mid.b, sin(u_mid * TAU), 0.002, "默认移动步幅中点匹配 sin(u*TAU)")
	ctx.near(p_loco_mid.a, absf(sin(u_mid * TAU)), 0.002, "默认移动起伏中点匹配 abs(sin(u*TAU))")

	var p_fx_0 := def_img.get_pixel(0, 2)
	var p_fx_mid := def_img.get_pixel(x_mid, 2)
	var p_fx_end := def_img.get_pixel(x_end, 2)
	ctx.near(p_fx_mid.r, sin(u_mid * TAU), 0.002, "默认待机呼吸中点匹配 sin(u*TAU)")
	ctx.near(p_fx_mid.g, sin(u_mid * PI), 0.002, "默认受击后仰中点匹配 sin(u*PI)")
	ctx.near(p_fx_0.b, 0.0, 0.001, "默认闪白曲线起点为 0")
	ctx.near(p_fx_mid.b, u_mid, 0.002, "默认闪白曲线线性映射")
	ctx.near(p_fx_end.b, 1.0, 0.001, "默认闪白曲线终点为 1")
	ctx.near(p_fx_mid.a, u_mid * u_mid * (3.0 - 2.0 * u_mid), 0.002, "默认移动混合平滑匹配 smoothstep")

	var cfg := _check_custom_curves(ctx, x_mid, u_mid)

	_check_generated_curves(ctx, def_img, x_mid)

	_check_material_binding(ctx, cfg)

	_check_monster_curves(ctx, denom)


func _check_custom_curves(ctx: ScenarioContext, x_mid: int, u_mid: float) -> UnitAnimConfig:
	var cfg := UnitAnimConfig.new()
	var arm_curve := Curve.new()
	arm_curve.min_value = -4.0
	arm_curve.max_value = 4.0
	arm_curve.add_point(Vector2(0.0, 0.0))
	arm_curve.add_point(Vector2(0.5, 2.75))
	arm_curve.add_point(Vector2(1.0, 0.0))
	cfg.attack_arm_curve = arm_curve

	var hop_curve := Curve.new()
	hop_curve.min_value = 0.0
	hop_curve.max_value = 2.0
	hop_curve.add_point(Vector2(0.0, 0.25))
	hop_curve.add_point(Vector2(0.5, 1.6))
	hop_curve.add_point(Vector2(1.0, 0.25))
	cfg.move_hop_curve = hop_curve

	var flash_c := Curve.new()
	flash_c.min_value = 0.0
	flash_c.max_value = 2.0
	flash_c.add_point(Vector2(0.0, 0.0))
	flash_c.add_point(Vector2(0.5, 1.4))
	flash_c.add_point(Vector2(1.0, 1.8))
	cfg.flash_curve = flash_c

	ctx.equal(cfg.custom_curve_count(), 3, "自定义曲线计数正确为 3")
	var tex_a := cfg.get_lut_texture()
	var tex_id := tex_a.get_instance_id()
	var img_a := tex_a.get_image()
	ctx.near(img_a.get_pixel(x_mid, 0).r, arm_curve.sample_baked(u_mid), 0.01, "自定义 attack_arm_curve 写入 Row0.R")
	ctx.near(img_a.get_pixel(x_mid, 1).r, hop_curve.sample_baked(u_mid), 0.01, "自定义 move_hop_curve 写入 Row1.R")
	ctx.near(img_a.get_pixel(x_mid, 2).b, flash_c.sample_baked(u_mid), 0.01, "自定义 flash_curve 写入 Row2.B")
	ctx.near(cfg.sample_hop(PI), 1.6, 0.02, "sample_hop(PI) 命中自定义跳跃曲线中点")
	ctx.near(cfg.sample_flash(0.5), 1.4, 0.02, "sample_flash(0.5) 命中自定义闪光曲线中点")

	arm_curve.set_point_value(1, -3.2)
	var tex_b := cfg.get_lut_texture()
	ctx.equal(tex_b.get_instance_id(), tex_id, "修改已绑定 Curve 后原位更新同一 ImageTexture 实例")
	ctx.near(cfg.get_lut_image().get_pixel(x_mid, 0).r, arm_curve.sample_baked(u_mid), 0.01, "修改 Curve 控制点后 LUT 同步更新")
	return cfg


func _check_generated_curves(ctx: ScenarioContext, def_img: Image, x_mid: int) -> void:
	var timing_cfg := UnitAnimConfig.new()
	var before_r := timing_cfg.get_lut_image().get_pixel(25, 0).r
	timing_cfg.attack_windup = 0.18
	var after_r := timing_cfg.get_lut_image().get_pixel(25, 0).r
	ctx.check(absf(before_r - after_r) > 1.5, "修改 attack_windup 会重烘焙回退攻击曲线")

	var pop_cfg := UnitAnimConfig.new()
	pop_cfg.populate_default_curves()
	ctx.equal(pop_cfg.custom_curve_count(), 12, "populate_default_curves 生成全部 12 条默认曲线")
	var pop_img := pop_cfg.get_lut_image()
	ctx.near(pop_img.get_pixel(x_mid, 1).r, def_img.get_pixel(x_mid, 1).r, 0.03, "默认生成跳跃曲线与回退公式高度一致")
	ctx.near(pop_img.get_pixel(x_mid, 2).a, def_img.get_pixel(x_mid, 2).a, 0.03, "默认生成混合曲线与回退公式高度一致")
	pop_cfg.clear_custom_curves()
	ctx.equal(pop_cfg.custom_curve_count(), 0, "clear_custom_curves 清空全部 12 条自定义曲线")


func _check_material_binding(ctx: ScenarioContext, cfg: UnitAnimConfig) -> void:
	var unit_shader := load("res://windows/Battle/shaders/lit_unit.gdshader") as Shader
	ctx.check(unit_shader != null, "lit_unit.gdshader 加载成功")
	if unit_shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = unit_shader
		cfg.apply_to_material(mat)
		ctx.equal(mat.get_shader_parameter("u_anim_lut"), cfg.get_lut_texture(), "apply_to_material 将 u_anim_lut 绑定到 ShaderMaterial")

	var m := MonsterData.new()
	m.anim_config = cfg
	var unit := BattleUnit.new()
	unit.cache_monster_visuals(m)
	ctx.equal(unit.anim_config, cfg, "BattleUnit.cache_monster_visuals 缓存 anim_config 引用")
	ctx.near(unit.anim_config.sample_hop(PI), 1.6, 0.02, "BattleUnit 可通过 anim_config.sample_hop 同步曲线速度")


func _check_monster_curves(ctx: ScenarioContext, denom: float) -> void:
	var core_anim_paths: Array[String] = [
		"res://base_mods/core/monsters/green_slime/green_slime_anim.tres",
		"res://base_mods/core/monsters/blue_slime/blue_slime_anim.tres",
		"res://base_mods/core/monsters/mud_slime/mud_slime_anim.tres",
		"res://base_mods/core/monsters/purple_slime/purple_slime_anim.tres",
		"res://base_mods/core/monsters/spiked_slime/spiked_slime_anim.tres",
		"res://base_mods/core/monsters/slime_king/slime_king_anim.tres",
		"res://base_mods/core/monsters/snake/snake_anim.tres",
		"res://base_mods/core/monsters/fu/fu_anim.tres",
	]
	for anim_path in core_anim_paths:
		var anim_res := ResourceLoader.load(anim_path) as UnitAnimConfig
		ctx.check(anim_res != null, "核心动画资源可加载为 UnitAnimConfig：" + anim_path.get_file())
		if anim_res == null:
			continue
		ctx.check(anim_res.custom_curve_count() >= 4, "已配置至少 4 条自定义曲线：" + anim_path.get_file())
		var anim_img := anim_res.get_lut_image()
		ctx.equal(anim_img.get_width(), UnitAnimConfig.LUT_WIDTH, "核心资源 LUT 宽度为 64：" + anim_path.get_file())
		ctx.equal(anim_img.get_height(), UnitAnimConfig.LUT_HEIGHT, "核心资源 LUT 高度为 4：" + anim_path.get_file())

	var green_cfg := ResourceLoader.load("res://base_mods/core/monsters/green_slime/green_slime_anim.tres") as UnitAnimConfig
	var king_cfg := ResourceLoader.load("res://base_mods/core/monsters/slime_king/slime_king_anim.tres") as UnitAnimConfig
	if green_cfg != null and king_cfg != null:
		var early_phase := TAU * 0.25
		ctx.check(
				king_cfg.sample_hop(early_phase) < green_cfg.sample_hop(early_phase),
				"史莱姆王起跳前蓄力比绿史莱姆更滞后"
		)

	var snake_cfg := ResourceLoader.load("res://base_mods/core/monsters/snake/snake_anim.tres") as UnitAnimConfig
	var fu_cfg := ResourceLoader.load("res://base_mods/core/monsters/fu/fu_anim.tres") as UnitAnimConfig
	if snake_cfg != null:
		var snake_img := snake_cfg.get_lut_image()
		ctx.check(snake_img.get_pixel(roundi(0.36 * denom), 0).b < -0.1, "蛇在蓄力点有明显盘身后缩")
		ctx.check(snake_img.get_pixel(roundi(0.50 * denom), 0).b > 0.25, "蛇在命中点有强前窜")
	if fu_cfg != null:
		var fu_img := fu_cfg.get_lut_image()
		ctx.check(fu_img.get_pixel(roundi(0.42 * denom), 0).b < -0.15, "蝮在蓄力点有更深盘身后缩")
		ctx.check(fu_img.get_pixel(roundi(0.54 * denom), 0).b > 0.28, "蝮在命中点有强力突刺")
