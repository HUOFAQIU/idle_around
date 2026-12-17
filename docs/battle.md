# 地图、战斗与掉落

> 类型：系统导航 | 状态：现行 | 核对：2026-12-17
> 代码：`game/battle/runtime/battle_session.gd::start`、`game/battle/runtime/battle_manager.gd::begin`

## 地图放入后没有开战

先查 `scripts/state/map_board.gd` 的 `submit()`。有空位时直接放入，满位时可暂存一张，已有待放地图时再次提交会被拒绝。检查返回结果和 `settle_pending()`，再追踪 BattleSession 的 `start()`。相关情景为 `scenario:map_place` 和 `scenario:map_system_stage1`、`scenario:map_system_stage2` 和 `scenario:map_system_stage3`。

## 本场参战配置

首次进入、手动重开、换图、通关和死亡等待结束均通过 BattleSession 的 `start()` 开场。BattleSim 提供配置构建函数，实际开场时才查询 Equipment。`game/battle/souls/battle_loadout_builder.gd` 按装备顺序保存魂器、锚点、模型、缩放、槽位和技能输入。空魂器也进入表现列表。独立情景可用 `start_with_slots()` 提供槽位。

`SoulRuntime.soul` 是原物品实例，供 SoulRuntimeDB 和界面查询。`combat_soul` 是本场脚本接收者，使用独立的属性、情绪、情绪范围、类型和标签。天气重算从槽位读取本场魂器加成。战中移走魂灵仍可查看充能，新装魂灵从下一场生效。验证见 `scenario:loadout_snapshot`。

## 战斗推进

正常模式下 BattleSession 的 `_physics_process()` 调用 `advance()` 推进地图和刷怪，`_process()` 与 `_physics_process()` 轮询单调时钟的自动恢复。手动模式用 `set_manual_time()` 和 `step_ticks()`。每个手动 tick 依次推进时钟、会话、单位、投射物和战斗管理器。只推进时钟会漏掉其他步骤。通关与死亡等待时仅推进时钟。通关和死亡等待共用 `BattleSession.wait_remaining`，停场时解除时钟监听。

装备调整暂停由 `BattleArena` 响应 `Inventory` 的调整信号通知 `BattleSession`，经 `BattlePauseTimer` 与 `BattleClock.paused` 冻结模拟与等待推进（与 `manual` 正交）。正常战斗调整完成后计满 10 秒单调实时自动继续本场；通关与死亡等待期间不追加 10 秒，仅冻结剩余等待。`BattleHud` 通过独立半透明灰色暂停图层显示全英文状态、倒计时期间提供 `RESUME`（立即继续本场）与 `RESTART` 按钮，游戏内仍无主动暂停入口。

| 现象 | 代码入口 | 情景名 |
|---|---|---|
| 时间或暂停异常 | `game/battle/runtime/battle_clock.gd`、`game/battle/runtime/battle_pause_timer.gd` | `scenario:battle_unified_runtime`、`scenario:battle_auto_pause` |
| 刷怪或拥挤异常 | `game/battle/crowd/`、会话的 `_drain_pending_spawns()` | `scenario:battle_crowd_and_spawn` |
| 目标或射程异常 | `game/battle/targeting/` | `scenario:battle_targeting_and_range` |
| 模拟结果与显示不一致 | `game/battle/runtime/battle_event.gd`、`windows/Battle/scripts/battle_hud.gd` | `scenario:battle_event_ports`、`scenario:battle_damage_numbers` |
| 掉落内容异常 | `game/content/items/loot_table.gd`、`game/battle/runtime/loot_roller.gd` | `scenario:loot_pipeline` |

魂灵充能与命中表现见[魂灵与 GAS](gas.md)。

[返回开发导航](INDEX.md)
