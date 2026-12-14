# 窗口、焦点与鼠标穿透

> 类型：系统导航 | 状态：现行 | 核对：2026-12-15
> 代码：`main/panel_manager.gd::toggle`、`main/Cube/Scripts/core/window_passthrough.gd`

## 窗口打开但无法操作

- 打开和关闭看 PanelManager 的 `toggle()`。面板可见时请求关闭，否则经 `open()` 调用面板的 `_open_window()`。
- 前后顺序看 `raise()`。它将可见面板移到前面并更新活动面板。焦点变化可追踪 `active_panel_changed`。
- 点击重叠区域时，先看 `get_top_panel_at()` 选中了谁，再看 `get_visible_panel_rects()` 和 WindowPassthrough 的穿透区域。
- 立方体面不可用时，检查 `game/flow/game_flow.gd` 的 `get_face_lock_state()`，再查 `main/Cube/Scripts/core/` 的锁定处理。

多容器窗口可跑 `scenario:vessel_multi_window`，工作台后处理开关可跑 `scenario:workbench_post_pixel_toggle`。桌面穿透还需在可见窗口中分别点击面板内部、重叠处和透明区域，确认输入落点。

[返回开发导航](INDEX.md)
