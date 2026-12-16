---
name: codex-handoff
description: 用户要求给 Codex 出方案、让 Codex 写代码、调用 codex exec 或并行派发 Codex 任务时使用。
---

# Codex 交接

当前 Agent 负责调研、规划和验收，Codex CLI 负责编码。仅在用户明确要求时接手修改业务代码。

## 目标与交付物

只读核对代码和测试，交付可直接派发的提示词。用户只要方案时到此为止。

- **目标**　说明使用场景、预期变化和必须保持的行为。
- **交付物**　明确改动范围、关键入口、测试和文档。遵循适用的 `AGENTS.md` 与 lint 规则。禁止越界改动和 `git commit`。
- **验收**　给出可复现的输入、预期结果和检查命令。要求自主修复本次引入的问题并复验，交付证据和剩余阻碍。

**用户明确确认方案后，才能调用 `codex exec`。**

## 派发任务

PowerShell 5.1 用空管道结束标准输入，避免等待。指令用单引号包裹，正文避开单引号。

```powershell
"" | codex exec -s workspace-write -C U:\Godot_Project\idle_around '<已确认的完整方案>'
```

- 先用默认沙箱。若沙箱阻止读取 `~/.codex/config.toml` 或联网，获准后在沙箱外用原命令和摘要重试。
- 并行时，每个独立任务加 `--worktree`，记录会话 ID。全部完成后统一审查、合入。

## 独立验收

1. 在目标工作区用 `git status -sb`、`git diff` 和 `git diff --cached` 区分已有改动与本次交付，另查新增文件。独立复现方案中的验收场景。
2. 仅改 Python 工具或文档时可先跑 `bash tools/check.sh --lint`。收尾运行 `bash tools/check.sh --all`。若 Windows 沙箱因 MSYS2 权限报错，获准后在沙箱外运行 `& 'C:\Program Files\Git\bin\bash.exe' tools/check.sh --all`。
3. 发现遗漏、越界或校验失败，交回 Codex 修复后复验。优先用 `"" | codex exec resume <会话ID> '<修复要求>'`，确定是最近会话时可用 `--last` 代替 ID。
4. 用中文简报改动（附文件链接）、审查结论和实测结果。
