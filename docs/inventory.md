# 背包、容器与拖拽

> 类型：系统导航 | 状态：现行 | 核对：2026-12-15
> 代码：`windows/Inventory/inventory_window.gd`、`game/inventory/grid_base_inventory_system/core/service/moving_item_service.gd::drop_on_grid`

## 从界面查到物品

背包换页时，窗口用 `Warehouse.page_name(page)` 取得容器名，再通过 `change_data_source()` 切换数据源。若只有某页显示错误，先核对 `scripts/state/warehouse.gd` 的页名和窗口绑定。

拖拽从 GBIS 的 `moving_item_service` 追踪。服务由 `game/inventory/grid_base_inventory_system/core/grid_base_inventory_system.gd` 管理。

| 现象 | 检查点 |
|---|---|
| 点击后没有拿起 | `pick_from_grid()`、`pick_from_container()` 和 `drag_started` |
| 放入目标格失败 | `drop_on_grid()`、`drop_on_container()` 的目标容器与格坐标 |
| 切档时提示无法放下 | `cancel()` 的返回值与 GameFlow 的 `_prepare_session_change()` |
| 当时正确，读档后回退 | [保存与恢复](lifecycle.md) 中的容器参与者 |

容器标识见 `scripts/state/container_ids.gd`。多窗口联动用 `scenario:vessel_multi_window`，持久化用 `scenario:save_roundtrip`。手动复现拖拽时记录来源页、目标页、格坐标和取消后的物品位置。

[返回开发导航](INDEX.md)
