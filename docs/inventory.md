# 背包、容器与拖拽

> 类型：系统导航 | 状态：现行 | 核对：2026-12-17
> 代码：`windows/Inventory/inventory_window.gd`、`game/inventory/grid_base_inventory_system/core/service/drag_controller.gd::drop_on_container`

## 从界面查到物品

仓库窗口用 `Warehouse.get_page_container(page)` 取得当前页，角色窗口用 `Equipment.vessel_grid()` 取得角色栏，魂器窗口使用魂器实例的内部容器。三者都通过 `InventoryView.bind()` 绑定，视图不再自行注册容器。仓库与角色栏同时打开时，Shift 加左键可将合法魂器装备或卸回当前仓库页。

`scripts/state/equipment.gd` 提供按行再按列排序的 `equipped_vessels()`、按序号查询的 `vessel_at()` 和按模板查找的 `find_soul()`。`is_combat_container()` 只认当前角色栏和已装备战斗魂器的内部容器实例。仓库初始化时把查询函数传给 GBIS。

GBIS 通过 `adjustment_started` 和 `adjustment_finished(quick)` 报告战斗装备调整。从装备侧拿起或成功写入装备侧时开始，连续交换、部分堆叠及恢复失败期间保持，手持归空时完成。拖拽完成时 `quick` 为假，战斗窗口只处理本场开始的拖拽。快捷移动成功只发完成，`quick` 为真。系统发放、读档和浏览不触发。通知时序见 `scenario:equipment_adjustments`。

容器名用于注册、查找与存档。放置、使用、交换、取消等操作直接传 ContainerData 实例。InventoryService 用 `add_template()` 从模板发放新实例，用 `add_instance()` 存入现有实例。魂器内部容器按实例绑定，取消拖拽时回到拿起时记录的容器。

商店与交易预留见 `game/inventory/grid_base_inventory_system/core/service/shop_service.gd::buy`。仓库初始化时把 `get_page_containers()` 注入 `delivery_targets`，避免交付落入角色战斗魂器栏。`can_deliver()` 与 `ContainerData.can_fit_with_stacks()` 只读预检堆叠余量与空格；`deliver_from()` 在预检后以移动语义转移，写入失败时恢复原锚点；`sell_item()` 仅在交易销毁时回调并保持移动与销毁分离。

拖拽从 GBIS 的 `drag_controller` 追踪。服务由 `game/inventory/grid_base_inventory_system/core/grid_base_inventory_system.gd` 组装。一次拖拽从 `drag_started` 到 `drag_ended`，连续交换时由 `held_changed` 刷新预览。成功写入目标时发出 `placed`，部分堆叠也会发出，余量仍在手中。取消时优先恢复原位，再尝试来源容器的其他位置。恢复失败会保留手持物并发出 `restore_failed`。

| 现象 | 检查点 |
|---|---|
| 点击后没有拿起 | `pick_from_container()` 和 `drag_started` |
| 放入目标格失败 | `drop_on_container()` 的目标容器与格坐标 |
| 切档时提示无法放下 | `cancel()` 的返回值与 GameFlow 的 `_prepare_session_change()` |
| 当时正确，读档后回退 | [保存与恢复](lifecycle.md) 中的容器参与者 |

容器标识见 `scripts/state/container_ids.gd`。拖拽与切档保护用 `scenario:drag_operations`，多窗口联动用 `scenario:vessel_multi_window`，磁盘持久化用 `scenario:save_disk_roundtrip`，交易预留与整体验收用 `scenario:inventory_refactor_acceptance`。手动复现拖拽时记录来源页、目标页、格坐标和取消后的物品位置。

[返回开发导航](INDEX.md)
