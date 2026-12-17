extends ScenarioCase


func case_name() -> StringName:
	return &"battle_weather_system"


func needs_main_scene() -> bool:
	return false


func run(ctx: ScenarioContext) -> void:
	_test_catalog_and_modifiers(ctx)
	await _test_headless_weather_lifecycle(ctx)
	await _test_arena_visual_sync(ctx)


func _test_catalog_and_modifiers(ctx: ScenarioContext) -> void:
	var clear := WeatherCatalog.get_weather(WeatherCatalog.CLEAR_WEATHER_ID)
	var rain := WeatherCatalog.get_weather(WeatherCatalog.RAIN_WEATHER_ID)
	ctx.check(clear != null and rain != null, "ModLoader 应加载 clear_weather 与 rain_weather")
	if clear != null:
		ctx.check(clear.has_tag(&"Clear"), "WeatherDef.has_tag 应支持简写标签")
		ctx.check(clear.has_tag(&"Weather.Clear"), "WeatherDef.has_tag 应支持完整标签")

	var map_data := MapData.new()
	map_data.weather_id = WeatherCatalog.RAIN_WEATHER_ID
	var mods := MapRunModifiers.new()
	ctx.equal(
			WeatherCatalog.resolve_map_weather_id(map_data, mods),
			WeatherCatalog.RAIN_WEATHER_ID,
			"未装天气修饰石时应取地图天气"
	)

	var stone := MapStoneData.new()
	stone.content_id = &"test_clear_stone"
	stone.display_name = "晴空石"
	stone.unlock_target = 1
	stone.override_weather_id = WeatherCatalog.CLEAR_WEATHER_ID
	ctx.check(stone.collect_problems().is_empty(), "有效天气 ID 的修饰石校验应通过")
	stone.apply_to_modifiers(mods)
	ctx.equal(
			WeatherCatalog.resolve_map_weather_id(map_data, mods),
			WeatherCatalog.CLEAR_WEATHER_ID,
			"修饰石 override_weather_id 应优先于地图天气"
	)


func _test_headless_weather_lifecycle(ctx: ScenarioContext) -> void:
	var host := Node.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(host)
	await tree.process_frame

	var units_root := Node.new()
	units_root.name = "UnitsRoot"
	host.add_child(units_root)

	var session := BattleSession.new()
	session.name = "WeatherTestSession"
	session.units_root = units_root
	host.add_child(session)
	await tree.process_frame

	var map_item := _rain_map()

	var starter := WeatherStarterSoul.new()
	var slots := SoulSlot.virtual_slots([starter])
	session.start_with_slots(slots, map_item)
	session.set_manual_time(true)

	var battle := session.battle
	ctx.check(battle != null and battle.weather != null, "BattleManager 应初始化 weather 系统")
	if battle == null:
		session.stop()
		host.queue_free()
		return

	var sand := SandstormTestWeather.new()
	var primal_sun := PrimalSunTestWeather.new()
	battle.weather.register_local_weather(sand)
	battle.weather.register_local_weather(primal_sun)

	ctx.equal(battle.weather.active_id(), WeatherCatalog.RAIN_WEATHER_ID, "开战时 BATTLE_STARTED 应触发并维持雨天")
	ctx.equal(battle.weather.base_id(), WeatherCatalog.RAIN_WEATHER_ID, "底图基础天气应为 rain_weather")
	ctx.check(battle.weather.is_override(), "BATTLE_STARTED 设置带时长的天气应处于覆写计时状态")
	var player := battle.player
	var rt := player.loadout[0]
	ctx.check(absf(rt.attributes.get_value(SoulAttrKeys.COOLDOWN_MAX) - 3.0) < 0.01, "雨天条件光环应将冷却降至 3.0s")

	var active := SoulRuntimeDB.get_runtime(starter).combat_soul as WeatherStarterSoul
	var enemy2 := await _check_sandstorm_ticks(ctx, battle, session, active, tree)
	var ticks_per_sec := battle.clock.ticks_per_second

	player.asc.set_base_value("health", 200.0)
	var heal_ctx := SoulCombatCtx.new()
	heal_ctx.owner_unit = player
	heal_ctx.source_runtime = rt
	heal_ctx.battle = battle
	heal_ctx.heal(player, 20.0)
	ctx.equal(player.health_attr.current_value, 210.0, "沙暴 CombatResolver 钩子应使治疗量减半")

	_check_sandstorm_priority(ctx, battle, session)

	session.step_ticks(ticks_per_sec * 2)
	await tree.process_frame

	ctx.equal(battle.weather.active_id(), WeatherCatalog.RAIN_WEATHER_ID, "沙暴到期后应回退到地图基础天气 rain_weather")
	ctx.check(not battle.weather.is_override(), "回退后不应再是临时覆写")
	ctx.check(not player.asc.has_tag(SandstormTestWeather.SPEED_TAG), "退出沙暴后天气附加效果应被自动清除")
	ctx.check(not enemy2.asc.has_tag(SandstormTestWeather.SPEED_TAG), "退出沙暴后敌人天气附加效果应被自动清除")
	ctx.check(absf(rt.attributes.get_value(SoulAttrKeys.COOLDOWN_MAX) - 3.0) < 0.01, "回退雨天后光环应重新按雨天计算为 3.0s")

	player.asc.set_base_value("health", 200.0)
	heal_ctx.heal(player, 20.0)
	ctx.equal(player.health_attr.current_value, 220.0, "退出沙暴后治疗量应恢复为 20")

	ctx.check(battle.weather.request_weather(&"primal_sun_test_weather", 5.0), "更高 tier=2 应成功覆盖")
	ctx.equal(battle.weather.active_id(), &"primal_sun_test_weather", "当前天气应切换为 tier=2 天气")

	session.stop()
	host.queue_free()
	await tree.process_frame


func _check_sandstorm_priority(
		ctx: ScenarioContext,
		battle: BattleManager,
		session: BattleSession
) -> void:
	ctx.check(
			not battle.weather.request_weather(WeatherCatalog.CLEAR_WEATHER_ID, 5.0),
			"tier=0 天气不能覆盖 tier=1 沙暴"
	)
	ctx.equal(battle.weather.active_id(), &"sandstorm_test_weather", "被阻止后仍应维持沙暴")

	var state_dict := session.get_state()
	ctx.equal(state_dict["weather"]["id"], "sandstorm_test_weather", "session.get_state 应包含当前天气")


func _rain_map() -> MapItemData:
	var map_data := MapData.new()
	map_data.content_id = &"test_weather_map"
	map_data.display_name = "雪雨测试图"
	map_data.mob_total = 1
	map_data.weather_id = WeatherCatalog.RAIN_WEATHER_ID
	var mob := MapSpawnPoolEntry.new()
	mob.monster_id = &"green_slime_monster"
	map_data.mob_pool = [mob]
	var map_item := MapItemData.new()
	map_item.map_data = map_data
	return map_item


func _check_sandstorm_ticks(
		ctx: ScenarioContext,
		battle: BattleManager,
		session: BattleSession,
		starter: WeatherStarterSoul,
		tree: SceneTree
) -> BattleUnit:
	var player := battle.player
	var rt := player.loadout[0]
	var player_hp_before := player.health_attr.current_value
	session.spawn_monster_for_test(&"green_slime_monster")
	var enemy1 := battle.enemies[0]
	enemy1.asc.add_tag(SandstormTestWeather.IMMUNE_TAG)

	ctx.check(battle.weather.request_weather(&"sandstorm_test_weather", 2.5), "tier=1 沙暴应覆盖 tier=0 雨天")
	ctx.check(starter.changed_count >= 1, "WEATHER_CHANGED 事件应通知魂灵")
	ctx.check(absf(rt.attributes.get_value(SoulAttrKeys.COOLDOWN_MAX) - 2.0) < 0.01, "沙暴 apply_aura 应将冷却降至 2.0s")
	ctx.check(player.asc.has_tag(SandstormTestWeather.SPEED_TAG), "进入沙暴应给在场单位施加天气效果")
	ctx.check(enemy1.asc.has_tag(SandstormTestWeather.SPEED_TAG), "进入沙暴应给在场敌人施加天气效果")

	session.spawn_monster_for_test(&"green_slime_monster")
	var enemy2 := battle.enemies[1]
	ctx.check(enemy2.asc.has_tag(SandstormTestWeather.SPEED_TAG), "沙暴期间后刷出怪物应自动获得天气效果")

	var enemy2_hp_before := enemy2.health_attr.current_value
	var enemy1_hp_before := enemy1.health_attr.current_value
	var ticks_per_sec := battle.clock.ticks_per_second
	session.step_ticks(ticks_per_sec + 2)
	await tree.process_frame

	ctx.check(starter.ticked_count >= 1, "沙暴 tick_interval 应触发 WEATHER_TICKED")
	ctx.check(player.health_attr.current_value < player_hp_before, "未免疫玩家应受到沙暴周期伤害")
	ctx.check(enemy2.health_attr.current_value < enemy2_hp_before, "未免疫敌人应受到沙暴周期伤害")
	ctx.equal(enemy1.health_attr.current_value, enemy1_hp_before, "带免疫标签单位不应受到沙暴伤害")
	return enemy2


func _test_arena_visual_sync(ctx: ScenarioContext) -> void:
	var arena_scene := load("res://windows/Battle/scenes/battle_arena.tscn") as PackedScene
	ctx.check(arena_scene != null, "battle_arena.tscn 应加载成功")
	if arena_scene == null:
		return
	var arena := arena_scene.instantiate() as BattleArena
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(arena)
	await tree.process_frame

	var map_data := MapData.new()
	map_data.content_id = &"arena_weather_test"
	map_data.display_name = "竞技场天气测试"
	map_data.mob_total = 1
	var mob := MapSpawnPoolEntry.new()
	mob.monster_id = &"green_slime_monster"
	map_data.mob_pool = [mob]
	var map_item := MapItemData.new()
	map_item.map_data = map_data

	arena.apply_map_visuals(map_data)
	arena.start_run(map_item)
	await tree.process_frame

	await _check_hud_controls(ctx, arena)
	var battle := arena.get_battle_session().battle
	ctx.equal(arena.get_weather_label(), "CLEAR", "开战初始 HUD 应显示 CLEAR")
	arena.view_3d._weather_ctrl.update(0.0, false, 1.0)
	ctx.check(
			(arena.view_3d._rig.post_mat.get_shader_parameter("u_levels") as Vector3).is_equal_approx(
					Vector3(18.0 / 255.0, 1.0, 1.0)
			),
			"晴朗天气初始 u_levels 应同步为 18/255"
	)
	ctx.check(battle.weather.request_weather(WeatherCatalog.RAIN_WEATHER_ID, 5.0), "战斗中切换雨天应成功")
	await tree.process_frame

	var clear_vis := WeatherCatalog.get_weather(WeatherCatalog.CLEAR_WEATHER_ID).visual_preset
	var rain_vis := WeatherCatalog.get_weather(WeatherCatalog.RAIN_WEATHER_ID).visual_preset

	_check_rain_transition(ctx, arena, clear_vis, rain_vis)

	_check_clear_transition(ctx, arena, battle, clear_vis, rain_vis)

	arena.stop_run()
	tree.root.remove_child(arena)
	arena.free()
	await tree.process_frame


func _check_hud_controls(ctx: ScenarioContext, arena: BattleArena) -> void:
	var hud := arena.ui
	hud.mute_btn.pressed.emit()
	ctx.check(arena.game.muted, "静音按钮应关闭本场战斗的音效")
	hud.pause_btn.pressed.emit()
	ctx.check(arena.paused, "点击暂停应让战斗停止推进")
	var dof := arena.view_3d.dof_enabled
	hud.dof_btn.pressed.emit()
	hud.perf_btn.pressed.emit()
	await arena.get_tree().process_frame
	ctx.equal(hud.banner_lbl.text, "PAUSED", "暂停状态应同步到 HUD")
	ctx.check(arena.view_3d.dof_enabled != dof, "景深按钮应切换战斗视图")
	ctx.equal(hud.dof_btn.text, "DOF:OFF" if dof else "DOF:ON", "按钮应显示当前景深状态")
	ctx.check(hud.perf_plate.is_visible_in_tree(), "性能按钮应显示统计面板")
	ctx.check(hud.perf_line1.text.begins_with("FPS "), "打开性能面板应刷新帧率")
	hud.perf_btn.pressed.emit()
	ctx.check(not hud.perf_plate.visible, "再次点击应隐藏统计面板")
	hud.dof_btn.pressed.emit()
	ctx.equal(arena.view_3d.dof_enabled, dof, "再次点击应恢复景深状态")
	hud.pause_btn.pressed.emit()
	ctx.check(not arena.paused, "再次点击暂停应恢复战斗")


func _check_rain_transition(
		ctx: ScenarioContext,
		arena: BattleArena,
		clear_vis: WeatherVisualPreset,
		rain_vis: WeatherVisualPreset
) -> void:
	ctx.equal(arena.ui.weather_btn.text, arena.get_weather_label(), "天气按钮应同步雨天倒计时")
	ctx.equal(arena.ui.weather_btn.tooltip_text, arena.get_weather_tooltip(), "天气提示应同步")
	var clear_vel_a := clear_vis.particle_a_vel
	var rain_vel_a := rain_vis.particle_a_vel
	var ctrl := arena.view_3d._weather_ctrl
	var sun_light := arena.view_3d.sun_light
	var world_mat := arena.view_3d._mat_world
	ctx.check(arena.view_3d.is_weather_transitioning(), "战斗中变天应进入平滑视觉过渡")
	ctx.check(arena.get_weather_label().begins_with("RAIN "), "战斗中限时雨天 HUD 应显示倒计时：%s" % arena.get_weather_label())

	ctrl.update(0.3, false, 1.0)
	var out_mat := ctrl.get_outgoing_particle_material()
	var in_mat := ctrl.get_active_particle_material()
	ctx.check((out_mat.get_shader_parameter("u_vel_a") as Vector3).is_equal_approx(clear_vel_a), "晴转雨前期退场槽应保持晴天粒子速度")
	ctx.check((in_mat.get_shader_parameter("u_vel_a") as Vector3).is_equal_approx(rain_vel_a), "晴转雨前期入场槽应独立持有雨天粒子速度")
	ctx.check(float(out_mat.get_shader_parameter("u_fade")) < 1.0, "晴转雨前期退场槽应正在淡出")
	ctx.check(is_zero_approx(float(in_mat.get_shader_parameter("u_fade"))), "晴转雨前期雨滴入场槽尚未到达时间窗")
	ctx.check(sun_light.light_energy < clear_vis.sun_energy - 0.1, "晴转雨前期天色应先变暗阴天：energy=%.3f" % sun_light.light_energy)
	ctx.check(is_zero_approx(float(world_mat.get_shader_parameter("u_wet"))), "晴转雨前期地面尚未变湿")

	for _i in 12:
		ctrl.update(0.1, false, 1.0)
	ctx.check(not arena.view_3d.is_weather_transitioning(), "晴转雨完成后 is_weather_transitioning 应为 false")
	ctx.check(is_equal_approx(float(in_mat.get_shader_parameter("u_fade")), 1.0), "晴转雨完成后雨滴槽淡入应为 1.0")
	ctx.check(is_equal_approx(float(world_mat.get_shader_parameter("u_wet")), 1.0), "晴转雨完成后地面应完全湿润")
	ctx.check(
			(arena.view_3d._rig.post_mat.get_shader_parameter("u_levels") as Vector3).is_equal_approx(
					Vector3(0.0, 1.0, 1.0)
			),
			"晴转雨完成后 u_levels 应过渡为雨天默认色阶"
	)


func _check_clear_transition(
		ctx: ScenarioContext,
		arena: BattleArena,
		battle: BattleManager,
		clear_vis: WeatherVisualPreset,
		rain_vis: WeatherVisualPreset
) -> void:
	var rain_vel_a := rain_vis.particle_a_vel
	var ctrl := arena.view_3d._weather_ctrl
	var sun_light := arena.view_3d.sun_light
	var world_mat := arena.view_3d._mat_world
	ctx.check(battle.weather.clear_override(), "清除临时雨天切回晴朗应成功")
	ctrl.update(0.3, false, 1.0)
	var sub_out_mat := ctrl.get_outgoing_particle_material()
	var sub_in_mat := ctrl.get_active_particle_material()
	var sub_out_fade := float(sub_out_mat.get_shader_parameter("u_fade"))
	ctx.check((sub_out_mat.get_shader_parameter("u_vel_a") as Vector3).is_equal_approx(rain_vel_a), "雨转晴前期退场槽应保持雨速淡出")
	ctx.check(sub_out_fade < 1.0 and sub_out_fade > 0.0, "雨转晴前期雨滴应正在停雨淡出：fade=%.3f" % sub_out_fade)
	ctx.check(is_zero_approx(float(sub_in_mat.get_shader_parameter("u_fade"))), "雨转晴前期晴天花粉槽尚未淡入")
	ctx.check(absf(sun_light.light_energy - rain_vis.sun_energy) < 0.02, "雨转晴前期应先停雨再放晴，天色仍保持阴雨：energy=%.3f" % sun_light.light_energy)
	ctx.check(is_equal_approx(float(world_mat.get_shader_parameter("u_wet")), 1.0), "雨转晴前期地面仍应保持湿润")

	ctrl.update(0.3, false, 1.0)
	ctx.check(is_zero_approx(float(sub_out_mat.get_shader_parameter("u_fade"))), "雨转晴中段雨滴应已停止")
	ctx.check(sun_light.light_energy > rain_vis.sun_energy + 0.05, "雨转晴中段停雨后天色应开始放晴")
	ctx.check(float(world_mat.get_shader_parameter("u_wet")) > 0.9, "雨转晴中段放晴时地面应仍偏湿润最后晾干")

	for _i in 10:
		ctrl.update(0.1, false, 1.0)
	ctx.check(not arena.view_3d.is_weather_transitioning(), "雨转晴完全结束后 is_weather_transitioning 应为 false")
	ctx.check(absf(sun_light.light_energy - clear_vis.sun_energy) < 0.02, "雨转晴结束后天色应恢复晴朗")
	ctx.check(is_zero_approx(float(world_mat.get_shader_parameter("u_wet"))), "雨转晴结束后地面应恢复干燥")
	ctx.check(is_equal_approx(float(sub_in_mat.get_shader_parameter("u_fade")), 1.0), "雨转晴结束后晴天粒子槽应恢复 1.0")
	ctx.check(
			(arena.view_3d._rig.post_mat.get_shader_parameter("u_levels") as Vector3).is_equal_approx(
					Vector3(18.0 / 255.0, 1.0, 1.0)
			),
			"雨转晴结束后 u_levels 应恢复为 18/255"
	)


class SandstormTestWeather:
	extends WeatherDef

	const IMMUNE_TAG: StringName = &"Weather.Immune.Sandstorm"
	const SPEED_TAG: StringName = &"Weather.Buff.SandstormSpeed"

	var _speed_effect: CombatEffectDef

	func _configure() -> void:
		content_id = &"sandstorm_test_weather"
		display_name = "测试沙暴"
		short_label = "SAND"
		description = "每 1 秒对未免疫单位造成 10 点伤害，并使治疗减半。"
		var t: Array[StringName] = [&"Weather.Sandstorm"]
		tags = t
		tier = 1
		tick_interval = 1.0
		visual_preset = WeatherVisualPreset.new()

		_speed_effect = CombatEffectDef.new()
		_speed_effect.policy = CombatEffectDef.Policy.INFINITE
		var gtags: Array[StringName] = [SPEED_TAG]
		_speed_effect.granted_tags = gtags
		var mod := CombatStatModifier.new()
		mod.attribute_name = "move_speed"
		mod.operation = CombatStatModifier.Operation.PERCENT_ADD
		mod.magnitude = -0.2
		var mods: Array[CombatStatModifier] = [mod]
		_speed_effect.modifiers = mods

	func on_unit_added(raw_ctx: Variant, raw_unit: Variant) -> void:
		var ctx := raw_ctx as WeatherRuntimeCtx
		var unit := raw_unit as BattleUnit
		if ctx == null or unit == null:
			return
		ctx.apply_weather_effect(unit, _speed_effect)

	func on_tick(raw_ctx: Variant) -> void:
		var ctx := raw_ctx as WeatherRuntimeCtx
		if ctx == null:
			return
		for unit in ctx.units_not_immune(IMMUNE_TAG):
			ctx.deal_weather_damage(unit, 10.0)

	func apply_aura(raw_ctx: Variant) -> void:
		var ctx := raw_ctx as SoulAuraCtx
		if ctx == null:
			return
		for entry in ctx.all_entries():
			if ctx.has_tag(entry, &"WeatherBuffed"):
				ctx.mul_to(entry, SoulAttrKeys.COOLDOWN_MAX, -0.5)

	func modify_effect_magnitude(
			_spec: Variant,
			_target: Variant,
			_source: Variant,
			effect_kind: int,
			amount: float
	) -> float:
		if effect_kind == CombatEffectDef.Kind.HEAL:
			return amount * 0.5
		return amount


class PrimalSunTestWeather:
	extends WeatherDef

	func _configure() -> void:
		content_id = &"primal_sun_test_weather"
		display_name = "终末烈日"
		short_label = "PSUN"
		var t: Array[StringName] = [&"Weather.Sun"]
		tags = t
		tier = 2
		visual_preset = WeatherVisualPreset.new()


class WeatherStarterSoul:
	extends SoulData

	var changed_count: int = 0
	var ticked_count: int = 0

	func _configure() -> void:
		item_name = "唤雨测试魂灵"
		content_id = &"weather_starter_test_soul"
		set_size(Size.SMALL)
		set_tags([&"WeatherBuffed"])
		base_attributes = {
			SoulAttrKeys.COOLDOWN_MAX: 4.0,
			SoulAttrKeys.HEAL: 20.0,
		}

	func compute_auras(ctx: SoulAuraCtx) -> void:
		if ctx.is_weather(WeatherCatalog.RAIN_WEATHER_ID):
			ctx.mul_self(SoulAttrKeys.COOLDOWN_MAX, -0.25)

	func on_use(ctx: SoulCombatCtx) -> void:
		ctx.heal(ctx.self_unit(), ctx.attr(SoulAttrKeys.HEAL))

	func event_hooks() -> Array[Dictionary]:
		return [
			{
				"name": "开局降雨",
				"events": [SoulEvents.BATTLE_STARTED],
				"handler": _on_battle_started,
			},
			{
				"name": "天气变化响应",
				"events": [SoulEvents.WEATHER_CHANGED],
				"handler": _on_weather_changed,
			},
			{
				"name": "天气脉动响应",
				"events": [SoulEvents.WEATHER_TICKED],
				"handler": _on_weather_ticked,
			},
		]

	func _on_battle_started(ctx: SoulCombatCtx) -> void:
		ctx.set_weather(WeatherCatalog.RAIN_WEATHER_ID, 3.0)

	func _on_weather_changed(_ctx: SoulCombatCtx) -> void:
		changed_count += 1

	func _on_weather_ticked(_ctx: SoulCombatCtx) -> void:
		ticked_count += 1
