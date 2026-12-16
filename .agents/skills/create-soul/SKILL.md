---
name: create-soul
description: 根据魂灵 Tooltip 草案、工坊导出或设计要求新增或修改魂灵，核对展示数值与实战效果。
---

# 魂灵制作

## 目标

让 Tooltip 描述与实际战斗一致。沿用草案已给出的名称、尺寸、类型、九环范围、暴击率与情绪区间。目录名和表现细节参照同类魂灵确定。仅当缺失信息会改变玩法且现有资料无法判定时，集中提出关键问题和推荐值。

## 交付物

- 在 `base_mods/core/souls/<stem>/<stem>_soul.gd` 实现单文件 `SoulData`，目录用 snake_case。在 `_configure()` 配置身份、属性、范围与文案，动态数值使用占位符。新增类型同步更新 `scripts/ui/soul_text.gd`。
- 按效果选择 `on_use`、`compute_auras`、`compute_derived` 或 `event_hooks`。核对命中 Cue 已在 `base_mods/core/mod.json` 注册并由 `declared_cues()` 声明。
- 新魂灵按字母序加入该清单的 `content.souls`，条目为 `{"id": "<stem>_soul", "path": "souls/<stem>/<stem>_soul.gd"}`。

## 验收

在 `tools/scenarios/cases/` 补充或更新情景，新用例注册到 `tools/scenarios/run.gd`。用相同输入对照 Tooltip 数值与战斗结果，按机制覆盖九环内外选敌、情绪区间端点、触发对象、跨魂器作用、叠层上限和战后重置等相关边界。按项目要求完成全量校验。
