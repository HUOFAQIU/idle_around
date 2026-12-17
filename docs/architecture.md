# 架构与启动

> 类型：系统导航 | 状态：现行 | 核对：2026-12-17
> 代码：`project.godot`、`main/Cube/Scenes/main.tscn`

## 从启动入口追踪

在 `project.godot` 查 `[autoload]` 的实际顺序和 `run/main_scene`。ContentDB 先建立空索引，随后 ModLoader 发现并挂载内容包，将有效条目登记到 ContentDB。业务系统通过 ContentDB 查询内容。Inventory 提供背包服务，ModCueRegistrar 与 CollectionDB 在 ModLoader 之后初始化。排查进入主场景前的错误，先看报错单例和它前面的依赖。

进入主场景后，窗口交互从 `main/panel_manager.gd` 查起。新游戏和切换存档由 GameFlow 协调。地图槽位状态在 MapBoard，单场战斗推进在 BattleSession。

## 判断改动放在哪里

| 问题 | 首先查看 |
|---|---|
| 内容定义或资源数据 | `game/content/`、`base_mods/core/mod.json` |
| 游戏规则、战斗与背包 | `game/` 下的对应系统 |
| 持久化、加载、共享状态 | `scripts/save/`、`scripts/mod/`、`scripts/state/` |
| 显示、窗口输入和主场景组装 | `windows/`、`main/` |

跨层引用看 `tools/lint/boundaries.toml`。先按最长路径前缀确定源文件和目标文件所属层。同层放行，跨层查源层的 `reads`。例如窗口可读取战斗逻辑，战斗逻辑不能反向读取窗口。拥挤处理、索敌、内容定义各有独立规则，背包的 `inventory-model` 为只读叶子层，`inventory-service` 仅允许读取 `inventory-model`，`inventory-interaction` 仅允许读取 `inventory-model` 与 `inventory-service`。

`tools/lint/dependency/index.py` 收集全局类名和 Autoload 名称，`tools/lint/dependency/scanner.py` 用这些名称识别代码中的引用。遇到依赖报错，即使没有写资源路径，也要检查这两类标识符。运行 `bash tools/check.sh --lint` 核对边界。

[返回开发导航](INDEX.md)
