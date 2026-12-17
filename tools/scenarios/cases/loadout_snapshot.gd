extends ScenarioCase


func case_name() -> StringName:
	return &"loadout_snapshot"


func run(ctx: ScenarioContext) -> void:
	var grid := Equipment.vessel_grid()
	if not grid.items.is_empty():
		ctx.check(false, "快照测试需要空角色栏")
		return
	var tree := Engine.get_main_loop() as SceneTree
	var session := BattleSession.new()
	session.units_root = Node.new()
	session.add_child(session.units_root)
	tree.root.add_child.call_deferred(session)
	await tree.process_frame
	_check_callbacks(ctx, session)
	_check_hits(ctx, session)
	session.stop()
	session.queue_free()
	grid.clear()
	await tree.process_frame
	var scene := load("res://windows/Battle/scenes/battle_arena.tscn") as PackedScene
	var arena := scene.instantiate() as BattleArena
	tree.root.add_child(arena)
	await tree.process_frame
	arena.game.toggle_mute()
	await _check_arena(ctx, arena, grid)
	arena.stop_run()
	arena.queue_free()
	grid.clear()
	await tree.process_frame


func _lamp() -> SoulVesselData:
	return ContentDB.get_vessel(&"mei_you_deng_vessel").make_instance() as SoulVesselData


func _soul() -> SoulData:
	var soul := ContentDB.get_soul(&"bing_cha_ji_soul").make_instance() as SoulData
	soul.emotions = {&"cooldown": 100, &"damage": 0}
	return soul


func _build() -> BattleLoadoutBuilder.Snapshot:
	return BattleLoadoutBuilder.from_grid(Equipment.vessel_grid(), Equipment.equipped_vessels())


func _modify(lamp: SoulVesselData, soul: SoulData) -> void:
	lamp.stat_bonuses[&"damage"] = 21.0
	soul.emotions[&"damage"] = 100
	soul.base_attributes[&"damage"] = 80.0
	soul.emotion_ranges[&"damage"] = Vector2(80.0, 95.0)


func _check_callbacks(ctx: ScenarioContext, session: BattleSession) -> void:
	var probe := WeatherProbe.new()
	var slots := SoulSlot.virtual_slots([probe])
	session.start_with_slots(slots, null)
	session.set_manual_time(true)
	var rt := SoulRuntimeDB.get_runtime(probe)
	probe.emotions[&"test"][0] = 17
	probe.base_attributes[&"damage"] = 50.0
	probe.types.clear()
	probe.use_rings = 1
	slots[0].column = 4
	var rain := WeatherCatalog.RAIN_WEATHER_ID
	ctx.check(session.battle.weather.request_weather(rain, 5.0), "触发天气重算")
	ctx.equal(rt.slot.column, 0, "修改传入槽位不改变本场位置")
	ctx.equal(rt.combat_soul.use_ring_mask(), 7, "射程使用本场输入")
	ctx.equal(rt.attributes.get_value(SoulAttrKeys.DAMAGE), 25.0, "天气回调读取原情绪、基础值与类型")
	session.start_with_slots(slots, null)
	ctx.check(session.battle.weather.request_weather(rain, 5.0), "新场再次触发天气重算")
	var next := SoulRuntimeDB.get_runtime(probe)
	ctx.equal(next.attributes.get_value(SoulAttrKeys.DAMAGE), 117.0, "新场回调读取新输入")
	ctx.equal(next.slot.column, 4, "显式传入的调整只在新场生效")


func _check_hits(ctx: ScenarioContext, session: BattleSession) -> void:
	var lamp := _lamp()
	var soul := _soul()
	lamp.stat_bonuses = {&"damage": 3.0}
	lamp.ensure_contents().add_item(soul)
	Equipment.vessel_grid().add_item(lamp)
	session.start(null, _build)
	var original := _hit(ctx, session)
	session.start(null, _build)
	_modify(lamp, soul)
	var changed := _hit(ctx, session)
	ctx.equal(changed, original, "修改原物品后切天气、重算、命中均与原配置一致")
	session.start(null, _build)
	var restarted := _hit(ctx, session)
	var other := _lamp()
	var next := _soul()
	_modify(other, next)
	other.ensure_contents().add_item(next)
	Equipment.vessel_grid().clear()
	Equipment.vessel_grid().add_item(other)
	session.start(null, _build)
	var control := _hit(ctx, session)
	ctx.equal(restarted, control, "新场读取新情绪、属性、魂器加成")
	print("SNAPSHOT ", original, changed, restarted, control)
	ctx.check(control.y > original.y, "新旧对照的实际命中伤害可区分")


func _hit(ctx: ScenarioContext, session: BattleSession) -> Vector2:
	session.set_manual_time(true)
	var battle := session.battle
	battle.rng.seed = 104729
	var runtime := battle.player.loadout[0]
	ctx.check(battle.weather.request_weather(WeatherCatalog.RAIN_WEATHER_ID, 5.0), "切换雨天")
	battle.player.soul_loadout.recompute_auras()
	session.spawn_monster_for_test(&"green_slime_monster")
	var target := battle.enemies[0]
	target.position = Vector2(45, 0)
	target.body_radius = 6.0
	target.max_health = 500.0
	target.asc.set_base_value("max_health", 500.0)
	target.asc.set_base_value("health", 500.0)
	battle.spatial.update(target)
	session.step_ticks(battle.ticks_for_seconds(1.2))
	var damage := 500.0 - target.health_attr.current_value
	ctx.check(damage > 0 and target.asc.has_tag(GameplayTags.State_Frozen), "实际释放冰叉戟并命中冻结")
	return Vector2(runtime.attributes.get_value(SoulAttrKeys.DAMAGE), damage)


func _map() -> MapItemData:
	var item := MapItemData.new()
	item.map_data = MapData.new()
	return item


func _check_arena(ctx: ScenarioContext, arena: BattleArena, grid: ContainerData) -> void:
	var a := _lamp()
	var b := _lamp()
	var empty := _lamp()
	var first := _soul()
	var second := _soul()
	var sibling := _soul()
	a.ensure_contents().add_item(first)
	a.contents.add_item(sibling)
	b.ensure_contents().add_item(second)
	grid.try_add_to_grid(empty, Vector2i(4, 0))
	grid.add_item(a)
	var session := arena.get_battle_session()
	var starts: Array[int] = []
	var record := func(_battle: BattleManager) -> void: starts.append(session.run_id)
	session.battle_started.connect(record)
	arena.start_run(_map())
	session.set_manual_time(true)
	var old := SoulRuntimeDB.get_runtime(first)
	var presenter := arena.game._presenter
	ctx.equal(session.loadout.vessels, [a, empty], "首次进入按位置保留空魂器")
	ctx.equal(session.loadout.anchors[empty], Vector2i(4, 0), "独立保存原始锚点")
	ctx.equal(presenter._cached_visual_vessels, [a, empty], "首场 3D 列表")
	var scale_before := a.visual_scale
	a.visual_scale = 2.8
	a.mesh_3d_path = ""
	grid.clear()
	grid.add_item(b)
	a.contents.clear()
	a.contents.add_item(sibling)
	session.step_ticks(1)
	ctx.equal(session.battle.player.loadout[0].soul, first, "原第一技能不随卸下变化")
	var next := session.battle.player.loadout[1]
	ctx.check(next.soul == sibling and next.slot.column == 2, "同模板第二技能保留原顺序与列")
	ctx.equal(presenter._cached_visual_vessels, [a, empty], "改装后本场 3D 归属不变")
	ctx.equal(session.loadout.scales[a], scale_before, "原件缩放变化不影响本场")
	ctx.check(session.loadout.meshes[a] != null, "已移走魂器仍保留本场模型")
	ctx.equal(SoulRuntimeDB.get_runtime(first), old, "移走后仍绑定同一运行时")
	ctx.check(SoulRuntimeDB.get_runtime(second) == null, "新装魂灵尚未激活")
	ctx.check(old.ability.charge_ratio() > 0.0, "原魂灵继续充能")
	var stale := session.battle.clock
	var old_bus := session.battle.events
	var old_player := session.battle.player
	arena.reset_run()
	session.set_manual_time(true)
	ctx.equal(presenter._cached_visual_vessels, [b], "重开同步切换 3D 列表")
	ctx.check(SoulRuntimeDB.get_runtime(first) == null, "旧实例解绑")
	ctx.check(SoulRuntimeDB.get_runtime(sibling) == null, "同模板实例独立解绑")
	ctx.check(SoulRuntimeDB.get_runtime(second) != null, "新实例已激活")
	ctx.check(old.event_runners.is_empty() and old.owner_unit == null, "旧事件和单位解绑")
	ctx.check(old_bus.emitted.get_connections().is_empty(), "旧场事件监听已解除")
	ctx.check(not old_player.died.is_connected(session._on_player_died), "旧角色死亡监听已解除")
	stale.advance(10.0)
	ctx.equal(starts.size(), 2, "手动重开后旧场时钟无效")
	await _check_waits(ctx, arena, grid, starts)
	session.battle_started.disconnect(record)


func _check_waits(
		ctx: ScenarioContext, arena: BattleArena, grid: ContainerData, starts: Array[int]
) -> void:
	var session := arena.get_battle_session()
	session.step_ticks(1)
	ctx.equal(session.session_state, BattleSession.SessionState.MAP_CLEARED_WAIT, "进入通关等待")
	grid.clear()
	var lamp := _lamp()
	grid.add_item(lamp)
	session.step_ticks(session.battle.ticks_for_seconds(5.0))
	ctx.equal(session.loadout.vessels, [lamp], "通关等待期间换装生效")
	ctx.equal(starts.size(), 3, "通关只开一场")
	session.battle.player.asc.set_base_value("health", 0.0)
	await arena.get_tree().process_frame
	ctx.equal(session.session_state, BattleSession.SessionState.PLAYER_DEAD_WAIT, "进入死亡等待")
	var soul := _soul()
	lamp.ensure_contents().add_item(soul)
	session.step_ticks(session.battle.ticks_for_seconds(3.0))
	ctx.check(SoulRuntimeDB.get_runtime(soul) != null, "死亡等待期间装入魂灵生效")
	ctx.equal(starts.size(), 4, "死亡只开一场")
	session.step_ticks(1)
	var stale := session.battle.clock
	grid.clear()
	arena.start_run(_map())
	stale.advance(10.0)
	ctx.equal(starts.size(), 5, "等待中换图只开一场")
	ctx.check(session.loadout.vessels.is_empty() and session.loadout.slots.is_empty(), "换图支持空配置")
	ctx.check(arena.game._presenter._cached_visual_vessels.is_empty(), "空配置清空 3D 列表")


class WeatherProbe extends SoulData:
	func _configure() -> void:
		set_size(Size.SMALL)
		set_types([&"Wolf"])
		base_attributes = {&"damage": 10.0}
		emotions = {&"test": [3]}
		use_rings = 7

	func compute_auras(ctx: SoulAuraCtx) -> void:
		if ctx.is_weather(WeatherCatalog.RAIN_WEATHER_ID):
			ctx.add_self(SoulAttrKeys.DAMAGE, float(emotions[&"test"][0]))

	func compute_derived(ctx: SoulAuraCtx) -> void:
		var bonus := float(base_attributes[&"damage"]) + 2.0 * ctx.count_type(&"Wolf")
		ctx.add_derived(SoulAttrKeys.DAMAGE, bonus)
