# idle_around 开发导航

按任务点击第一列进入专题。代码路径相对仓库根目录。发现文档与代码冲突时，先向用户说明差异并等待确认，详见[决策记录](decisions.md)。

## 需求与代码路由

| 你要做什么 | 先读 | 代码入口 |
|---|---|---|
| [架构与启动](architecture.md) | `architecture.md` | `project.godot`、`main/Cube/Scenes/main.tscn` |
| [开局、切换存档与恢复](lifecycle.md) | `lifecycle.md` | `game/flow/game_flow.gd`、`scripts/save/save_manager.gd` |
| [背包、容器与拖拽](inventory.md) | `inventory.md` | `windows/Inventory/inventory_window.gd`、`scripts/state/equipment.gd`、`game/inventory/grid_base_inventory_system/core/service/drag_controller.gd` |
| [地图、战斗与掉落](battle.md) | `battle.md` | `game/battle/runtime/battle_session.gd`、`game/battle/runtime/battle_manager.gd` |
| [魂灵、技能与 GAS](gas.md) | `gas.md` | `game/battle/souls/soul_runtime.gd`、`game/battle/abilities/charged_ability.gd` |
| [官方内容与 Mod 加载](mod.md) | `mod.md` | `base_mods/core/mod.json`、`scripts/mod/mod_loader.gd`、`scripts/content/content_db.gd` |
| [窗口、焦点与鼠标穿透](ui.md) | `ui.md` | `main/panel_manager.gd`、`main/Cube/Scripts/core/window_passthrough.gd` |
| [开发约定与决策记录](decisions.md) | `decisions.md` | `tools/lint/boundaries.toml`、`tools/scenarios/run.gd` |
| [地图放置与排队](battle.md) | `battle.md` | `scripts/state/map_board.gd` |
| [排查掉落结果](battle.md) | `battle.md` | `game/battle/runtime/loot_roller.gd` |
| [排查物品读档后回退](lifecycle.md) | `inventory.md`、`lifecycle.md` | `scripts/save/container_save_participant.gd` |

## 验证改动

在仓库根目录运行。单项情景名见各专题，可一次指定多个。

用 `bash tools/check.sh --format-check` 只读列出需要格式化的首方脚本，有待处理文件时返回 1。用 `bash tools/check.sh --format` 写回可自动修复的格式，随后运行全量校验。格式化会跳过生成文件，复杂表达式和回调需结合 lint 明细人工核对。

```bash
bash tools/check.sh --scenario vessel_multi_window save_roundtrip
bash tools/check.sh --lint
bash tools/check.sh --all
```

全量校验包含 lint、Godot 编译检查和全部情景。修改文档后也要检查指向的函数和行为，路径存在并不保证描述仍然准确。
