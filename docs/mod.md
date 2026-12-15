# 官方内容与 Mod 加载

> 类型：系统导航 | 状态：现行 | 核对：2026-12-15
> 代码：`base_mods/core/mod.json`、`scripts/mod/mod_loader.gd::get_load_order`、`scripts/content/content_db.gd::get_soul`

## 加载顺序

1. `ContentDB` 先建立空的内容索引。`ModLoader` 读取 `user://mods.cfg`，由 `scripts/mod/mod_discovery.gd` 查找内置和用户目录下的清单，检查 ID、游戏版本和命名空间。
2. `scripts/mod/mod_config.gd` 将始终启用的 Core 排在最前，其余内置内容随后。用户包按保存的顺序排列，未排序项按 ID 追加。启用和排序修改在重启后生效。
3. `ModLoader.get_user_order()` 包含已禁用项。`ModLoader.get_load_order()` 只包含本次通过覆盖路径校验、成功加载的目录和 PCK，索引从零连续编号。单包失败不影响后续包。
4. `scripts/mod/mod_content_loader.gd` 逐条读取和校验资源并登记到 ContentDB。全部登记后由 `scripts/mod/mod_injection_applier.gd` 按加载顺序应用注入。已加载的包仍可能有无效条目。

## 内容包边界

第三方包独立扩展 Core。清单不提供依赖或排序约束字段，未知字段只发出警告。普通内容 ID 使用 `包名:本地ID`，Core 使用无前缀 ID。地图、怪物、天气、掉落和注入中的内容 ID 只能引用 Core 或本包。多个包可以分别向同一张官方地图追加怪物。

覆盖声明不能指向其他包的资源目录。声明校验无法隔离任意 GDScript 或检查 PCK 内所有文件，只加载可信来源的包。

## 内容未出现时

先看 `ModLoader.get_errors()` 和 `ModLoader.get_warnings()`，再用 `ContentDB.get_soul()`、`ContentDB.get_monster()`、`ContentDB.get_map()` 等查询。通过 `ContentDB.get_entries(kind)` 的条目检查来源和路径。表现缺失时检查 `scripts/mod/mod_cue_registrar.gd`。

修改后重启进程，核对目标 ID，并按内容运行战斗或地图情景。排序、挂载和查询的回归测试见 `tools/scenarios/cases/core_invariants.gd`。

[返回开发导航](INDEX.md)
