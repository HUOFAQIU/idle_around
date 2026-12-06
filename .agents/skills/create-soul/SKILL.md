---
name: create-soul
description: Tooltip 优先的魂灵制作流程：接收用户撰写的 Tooltip 草案，核对歧义规则直到双方一致，然后生成单文件 `*_soul.gd`、登记 `mod.json` 并补全情景测试。
---

# Tooltip 优先魂灵制作工作流

当用户提出新魂灵的 Tooltip 草案或修改现有魂灵设计时，按以下 3 步执行：

## 第 1 步：解析 Tooltip 草案，只问有歧义的策划细节
在写任何代码前，先用一张短核对单与用户对齐所有可能存在歧义的规则，**每项给出推荐默认值**，方便用户直接回复“ok”或局部修改：

- 若用户粘贴的是魂灵工坊导出的 `【魂灵 Tooltip 草稿】`，直接采纳其中已写明的名称、尺寸、类型、九环使用范围、暴击率与情绪区间，**不再重复确认这些已定字段**，仅就英文目录名、效果文案里的歧义规则与表现 Cue 做精简核对：

1. **基础身份**：英文目录名（snake_case，如 `han_shuang_lang`）、未指定时的中文名/尺寸/类型/标签；若出现未在 `scripts/ui/soul_text.gd` 登记的新类型则同步补全。
2. **目标与九环范围**：选敌方式（最近 / 血量百分比最低 / 随机 / 全体）、范围外是否空等；若草稿未给 `use_rings` 则补确认。
3. **触发与叠层边界**（若有被动或局内成长）：触发事件 `SoulEvents.*`、是否含自身、是否跨魂器、上限与战斗结束是否重置。
4. **情绪区间与动态占位符**：若草稿写了固定数值但未写 `emotion_ranges`，确认是否需要参与情绪浮动；生成 `.gd` 时把需动态显示的数值转为 `{damage}` / `{cooldown}` 等占位符。
5. **表现**：瞬发还是投射物（速度/颜色）、命中 Cue 标签（须在 `base_mods/core/mod.json` 的 `cues` 中存在，并在 `declared_cues()` 中声明）。

## 第 2 步：达成一致后生成单文件 `.gd` 并登记
1. 新建 `base_mods/core/souls/<stem>/<stem>_soul.gd`，`extends SoulData`：
   - 在 `_configure()` 中设置 `item_name`、`set_size(...)`、`set_types(...)`、`set_tags(...)`、`use_rings`、`base_attributes`、`emotion_ranges` 与 `set_tooltip(...)`。
   - 主动释放实现 `on_use(ctx: SoulCombatCtx)`；光环/派生实现 `compute_auras(ctx: SoulAuraCtx)` 与 `compute_derived(ctx: SoulAuraCtx)`；被动事件实现 `event_hooks() -> Array[Dictionary]`；固定文案变量实现 `tooltip_vars(preview)` 或 `ctx.set_var(...)`。
   - 遵循项目 lint 约束：不写普通 `#` 注释、不内联 `Color(...)`、不跨层引用 `GameplayTags` 或 `GameColors`。
2. 在 `base_mods/core/mod.json` 的 `content.souls` 中按字母序登记 `{"id": "<stem>_soul", "path": "souls/<stem>/<stem>_soul.gd"}`。

## 第 3 步：自证与验收
1. 补充或更新情景测试（如在 `tools/scenarios/cases/` 下验证该魂灵的 Tooltip 渲染数值、光环派生、触发逻辑与实际战斗效果一致）。
2. 运行全量校验：
   ```bash
   bash tools/check.sh --all
   ```
   确认 lint、Godot 编译检查与全部情景测试全部通过。
