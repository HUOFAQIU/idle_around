# 地图、战斗与掉落

> 类型：系统导航 | 状态：现行 | 核对：2026-12-15
> 代码：`game/battle/runtime/battle_session.gd::start`、`game/battle/runtime/battle_manager.gd::begin`

## 地图放入后没有开战

先查 `scripts/state/map_board.gd` 的 `submit()`。有空位时直接放入，满位时可暂存一张，已有待放地图时再次提交会被拒绝。检查返回结果和 `settle_pending()`，再追踪 BattleSession 的 `start()`。相关情景为 `scenario:map_place` 和 `scenario:map_system_stage1`、`scenario:map_system_stage2` 和 `scenario:map_system_stage3`。

## 战斗推进

正常模式下 BattleSession 的 `_physics_process()` 调用 `advance()` 推进地图和刷怪。手动模式用 `set_manual_time()` 和 `step_ticks()`。每个手动 tick 依次推进时钟、会话、单位、投射物和战斗管理器。只推进时钟会漏掉其他步骤。

| 现象 | 代码入口 | 情景名 |
|---|---|---|
| 时间或暂停异常 | `game/battle/runtime/battle_clock.gd` | `scenario:battle_unified_runtime` |
| 刷怪或拥挤异常 | `game/battle/crowd/`、会话的 `_drain_pending_spawns()` | `scenario:battle_crowd_and_spawn` |
| 目标或射程异常 | `game/battle/targeting/` | `scenario:battle_targeting_and_range` |
| 模拟结果与显示不一致 | `game/battle/runtime/battle_event.gd`、`windows/Battle/scripts/battle_hud.gd` | `scenario:battle_event_ports`、`scenario:battle_damage_numbers` |
| 掉落内容异常 | `game/content/items/loot_table.gd`、`game/battle/runtime/loot_roller.gd` | `scenario:loot_pipeline` |

魂灵充能与命中表现见[魂灵与 GAS](gas.md)。

[返回开发导航](INDEX.md)
