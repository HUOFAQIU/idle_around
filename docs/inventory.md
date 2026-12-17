# 背包、容器与拖拽

> 类型：系统导航 | 状态：现行 | 核对：2026-12-16
> 代码：`windows/Inventory/inventory_window.gd`、`game/inventory/grid_base_inventory_system/core/service/drag_controller.gd::drop_on_container`

## 从界面查到物品

背包换页时，窗口用 `Warehouse.page_name(page)` 取得容器名，再通过 `change_data_source()` 切换数据源。若只有某页显示错误，先核对 `scripts/state/warehouse.gd` 的页名和窗口绑定。

容器名用于注册、查找与存档。放置、使用、交换、取消等操作直接传 ContainerData 实例。InventoryService 用 `add_template()` 从模板发放新实例，用 `add_instance()` 存入现有实例。魂器内部容器按实例绑定，取消拖拽时回到拿起时记录的容器。

拖拽从 GBIS 的 `drag_controller` 追踪。服务由 `game/inventory/grid_base_inventory_system/core/grid_base_inventory_system.gd` 组装。一次拖拽从 `drag_started` 到 `drag_ended`，连续交换时由 `held_changed` 刷新预览。成功写入目标时发出 `placed`，部分堆叠也会发出，余量仍在手中。取消时优先恢复原位，再尝试来源容器的其他位置。恢复失败会保留手持物并发出 `restore_failed`。

| 现象 | 检查点 |
|---|---|
| 点击后没有拿起 | `pick_from_container()` 和 `drag_started` |
| 放入目标格失败 | `drop_on_container()` 的目标容器与格坐标 |
| 切档时提示无法放下 | `cancel()` 的返回值与 GameFlow 的 `_prepare_session_change()` |
| 当时正确，读档后回退 | [保存与恢复](lifecycle.md) 中的容器参与者 |

容器标识见 `scripts/state/container_ids.gd`。拖拽与切档保护用 `scenario:drag_operations`，多窗口联动用 `scenario:vessel_multi_window`，磁盘持久化用 `scenario:save_disk_roundtrip`。手动复现拖拽时记录来源页、目标页、格坐标和取消后的物品位置。

[返回开发导航](INDEX.md)
