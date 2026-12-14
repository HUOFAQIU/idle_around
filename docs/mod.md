# 官方内容与 Mod 加载

> 类型：系统导航 | 状态：现行 | 核对：2026-12-15
> 代码：`base_mods/core/mod.json`、`scripts/mod/mod_loader.gd::get_soul`

## 内容未出现时按加载顺序检查

1. 核对官方清单中的 ID 和资源路径。根路径定义在 `scripts/mod/mod_paths.gd`。
2. ModLoader 的 `_init()` 读取配置和用户顺序。`scripts/mod/mod_discovery.gd` 负责发现、依赖解析和启用项排序。比较 `get_user_order()` 和 `get_load_order()` 可以区分用户排序与实际加载顺序。
3. `_mount_all()` 先挂载，随后注册表执行 `load_all()`。内容校验见 `scripts/mod/mod_content_validator.gd`，登记见 `scripts/mod/mod_content_registry.gd`。
4. 先查看 `get_errors()`、`get_warnings()`，再用 `get_soul()`、`get_monster()`、`get_map()` 等按类型查询。表现缺失还要检查 `scripts/mod/mod_cue_registrar.gd`。

修改后重新启动进程，核对目标 ID 是否能查到。按内容选择战斗或地图情景，新增内容需额外验证实际资源。

[返回开发导航](INDEX.md)
