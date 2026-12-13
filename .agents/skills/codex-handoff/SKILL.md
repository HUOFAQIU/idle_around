---
name: codex-handoff
description: >-
  规划与验收由当前 Agent 负责、编码由 Codex 执行的协作工作流。当用户要求让 Codex 干活、给 Codex 出方案、调用 codex exec 执行或并行派发 Codex 任务时使用。
---

# Codex 协作交接工作流

当用户希望由当前 Agent 负责调研、拆方案与验收，由 Codex CLI（`codex exec`）负责写代码时，按以下 3 步执行。**默认不替 Codex 手改业务代码**，除非用户明确改由当前 Agent 直接修改。

## 第 1 步：只读调研并定方案
先只读核对相关代码与测试，整理出可执行、无歧义的改动清单：
1. **目标与非目标**：明确要做什么，以及哪些代码不要碰。
2. **逐文件改动清单**：列出精确路径、类/函数/行号范围与具体逻辑。
3. **项目约束与避坑点**：同步 `AGENTS.md` 规则（中文交流、`addons/` 只读、不留兼容垫片）及对应 lint 约束（如不写普通 `#` 注释等）。
4. **范围限制**：禁止修改范围外文件，禁止执行 `git commit`。
5. **验收命令与通过标准**。

> **必须先向用户完整呈现上述方案并等待用户明确确认，再进入第 2 步派发 Codex 执行；未经用户确认不得直接调用 `codex exec`。**

## 第 2 步：派发给 Codex CLI 执行

在当前 Windows PowerShell 5.1 环境下注意以下实测要点：
- **显式关闭 stdin**：命令前加 `"" |`，防止非 TTY 管道下卡在 `Reading additional input from stdin...`。
- **用单引号包裹 Prompt**：避免 PowerShell 把双引号内的反引号当作转义符；Prompt 正文中不要包含单引号。
- **沙盒处理**：先按默认沙盒尝试；若因无法访问 `~/.codex/config.toml` 或无网络失败，用完全相同的命令和摘要切到非沙盒执行。

标准单任务调用：
```powershell
"" | codex exec -s workspace-write -C u:\Godot_Project\idle_around '<完整且精确的方案指令>'
```

- **多独立子任务并行**：给每个子任务追加 `--worktree`（`"" | codex exec --worktree -s workspace-write ...`），避免并行互踩文件，全部完成后统一审查合入。
- **返工修复**：若验收发现问题，优先继续原会话修订：
  ```powershell
  "" | codex exec resume --last '<具体修复要求>'
  ```

## 第 3 步：独立 Review 与收尾验收
Codex 执行完毕后，必须由当前 Agent 独立核查，不直接轻信 Codex 自述：
1. **检查改动范围**：运行 `git status -sb` 与 `git diff`，逐项对照方案核对逻辑、边界与文件范围；如有遗漏或越界，交回 Codex 修复。
2. **独立跑校验**：
   - 仅改 Python 工具或文档：运行
     - `python -X utf8 -I -m unittest discover -s tools/lint/tests -v`
     - `python -X utf8 -I tools/lint/runner.py --root . --all`
     - `python -X utf8 -I tools/lint/index_meta.py --root .`
   - 改动 `.gd` / `.tscn` / `.tres` 或运行时逻辑：运行完整校验 `bash tools/check.sh --all`（Windows 沙盒内 Git Bash 可能因 MSYS2 内核对象权限失败，可改用非沙盒运行 `& 'C:\Program Files\Git\bin\bash.exe' tools/check.sh --all`）。
3. **简明汇报**：用中文总结改动清单（附文件链接）、`git diff` Review 结论及实测通过的验收结果。
