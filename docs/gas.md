# 魂灵、技能与 GAS

> 类型：系统导航 | 状态：现行 | 核对：2026-12-15
> 代码：`game/battle/souls/soul_runtime.gd::refresh_from_ability`、`game/battle/abilities/charged_ability.gd::advance_charge`

## 从定义追到战斗实例

1. 用 `ContentDB.get_soul()` 核对内容 ID。魂灵资源类型见 `game/inventory/grid_base_inventory_system/core/model/item/soul_data.gd`。
2. 在 SoulRuntime 上检查绑定的 `soul`、`slot` 和 `owner_unit`。比较 `counters` 中的激活、释放和空放次数，判断问题发生在哪一步。
3. 充能速度看 ChargedAbility 的 `effective_cooldown()` 和 `advance_charge()`。已充满却无法激活时看 `can_activate_now()`、激活锁和冻结状态。事件触发看 `game/battle/abilities/soul_event_runner.gd`。
4. 标签定义见 `godot_gas/gameplay_tags.gd`。命中表现看战斗事件中的 `hit_cue`、`cue_tag` 和 `direction`。

可参考 `tools/scenarios/cases/battle_kong_lang_gas.gd` 对战斗事件的订阅方式。相关情景有 `scenario:soul_unified_core`、`scenario:soul_emotion_roll`、`scenario:battle_kong_lang_gas` 和 `scenario:battle_bing_cha_ji`。

[返回开发导航](INDEX.md)
