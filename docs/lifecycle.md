# 开局、切换存档与恢复

> 类型：系统导航 | 状态：现行 | 核对：2026-12-15
> 代码：`game/flow/game_flow.gd::request_load_slot`、`scripts/save/save_manager.gd::load_slot`

## 开局与切档

新建角色先查 GameFlow 的 `request_new_game()` 和 `create_new_game()`。普通读档从 `request_load_slot()` 开始。

1. 检查槽位是否有数据、摘要是否兼容。游戏中重复选择当前槽位只请求聚焦菜单，不重新加载。
2. `_prepare_session_change()` 尝试取消拖拽。无法放回物品时中止，成功后发出 `session_will_change`。
3. 游戏中切换槽位前保存当前进度。只读档会提示并允许继续，普通写入失败则停止切换。
4. `SaveManager.load_slot()` 成功后，GameFlow 更新角色、游戏状态和界面焦点。

## 保存后数据丢失

在 `scripts/save/save_pipeline.gd` 中，`collect()` 让各参与者执行 `collect_into()`，再由 `save_document()` 写入。恢复分两轮，所有参与者先执行 `apply_from()`，再执行 `finish_load()`。返回的布尔值表示是否需要回写。

背包查 `scripts/save/container_save_participant.gd`，地图查 `scripts/save/map_board_save_participant.gd`，磁盘读写查 `scripts/save/disk_save_storage.gd`。先确认数据是否进入存档，再看恢复后的状态。

验证用 `bash tools/check.sh --scenario save_roundtrip`。

[返回开发导航](INDEX.md)
