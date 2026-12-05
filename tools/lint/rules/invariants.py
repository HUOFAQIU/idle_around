"""架构边界、入口约束与项目全局不变量规则。"""

import re
from pathlib import Path

from context import FileContext
from diagnostics import Diagnostic

from .base import Rule

CREATE_TIMER = re.compile(r"\bcreate_timer\s*\(")
ADDON_PATH_EXTENDS = re.compile(r"""^\s*extends\s+["']res://addons/""")
SAVE_LOAD_SLOT = re.compile(r"\bSaveManager\.load_slot\s*\(")
BATTLE_BEGIN = re.compile(r"\bbattle\.begin\s*\(|\bBattleManager\.begin\s*\(")
OPEN_WINDOW = re.compile(r"\b_open_window\s*\(")
SET_LOCKED = re.compile(r"\bset_locked\s*\(")
MOUSE_PASSTHROUGH_FLAG = re.compile(r"\bWINDOW_FLAG_MOUSE_PASSTHROUGH\b")
ENSURE_CONTENTS = re.compile(r"\bensure_contents\s*\(")
TELEMETRY_RECORD = re.compile(r"\bCombatTelemetry\.record\s*\(")
PRINT_RICH = re.compile(r"\bprint_rich\s*\(")
GET_STATE_CALL = re.compile(r"\bget_state\s*\(")
BARE_EDITOR_IFACE = re.compile(r"\bEditorInterface\b")
GBIS_SERVICE_NEW = re.compile(
    r"\b(?:InventoryService|ShopService|MovingItemService|ItemFocusService)\.new\s*\("
)
PRELOAD_BASE_MODS = re.compile(
    r"""(?:preload|ext_resource[^\]]*path=)\s*\(?\s*["']res://base_mods/"""
)
CONTAINER_CONST_RE = re.compile(
    r"""^\s*const\s+(VESSEL_GRID|MAIN_INVENTORY|SHOP)\s*(?::\s*\w+)?\s*=\s*["']([^"']+)["']"""
)
SCENE_CONTAINER_RE = re.compile(r'^\s*container_name\s*=\s*"([^"]+)"')
RUN_CASE_PRELOAD_RE = re.compile(
    r"""preload\(\s*["']res://tools/scenarios/cases/([^"']+\.gd)["']\s*\)"""
)

CONTAINER_SCENES: tuple[tuple[str, str], ...] = (
    ("windows/Character/character_window.tscn", "VESSEL_GRID"),
    ("windows/Inventory/inventory_window.tscn", "MAIN_INVENTORY"),
    ("windows/Shop/shop_window.tscn", "SHOP"),
)


class ProjectInvariantsRule(Rule):
    id = "project-invariants"
    description = "受限入口、战斗时钟、容器同步、场景测试注册与 project.godot 全局不变量"
    severity = "error"
    extensions = frozenset({".gd"})

    def __init__(self, root: Path) -> None:
        self._root = root.resolve()

    def check_global(self) -> list[Diagnostic]:
        findings: list[Diagnostic] = []
        findings.extend(self._check_project_godot())
        findings.extend(self._check_scenario_registry())
        findings.extend(self._check_container_ids())
        findings.extend(self._check_forbidden_paths())
        findings.extend(self._check_main_scene_no_base_mods())
        findings.extend(self._check_export_presets())
        return findings

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        rel = ctx.relative or ""
        findings: list[Diagnostic] = []

        for line_no, line in ctx.masked_code_lines:
            if rel.startswith("game/battle/") and CREATE_TIMER.search(line):
                findings.append(self._diag(ctx, line_no, "game/battle/ 内禁止 create_timer()；改用 BattleClock.wait_ticks()"))
            if SAVE_LOAD_SLOT.search(line) and rel != "game/flow/game_flow.gd" and not rel.startswith("scripts/test_api/"):
                findings.append(self._diag(ctx, line_no, "常规读档须经 GameFlow.request_load_slot()，禁止直调 SaveManager.load_slot()"))
            if BATTLE_BEGIN.search(line) and rel != "game/battle/runtime/battle_session.gd":
                findings.append(self._diag(ctx, line_no, "BattleManager.begin() 仅允许由 BattleSession 调用"))
            if OPEN_WINDOW.search(line) and rel != "main/panel_manager.gd" and not rel.startswith("windows/"):
                findings.append(self._diag(ctx, line_no, "_open_window() 仅允许由 PanelManager 与 windows/ 面板调用"))
            if SET_LOCKED.search(line) and not rel.startswith("main/Cube/Scripts/core/"):
                findings.append(self._diag(ctx, line_no, "面锁定状态仅由 main/Cube/Scripts/core/ 驱动，禁止其他脚本直调 set_locked()"))
            if MOUSE_PASSTHROUGH_FLAG.search(line):
                findings.append(self._diag(ctx, line_no, "禁止用 WINDOW_FLAG_MOUSE_PASSTHROUGH 替代 WindowPassthrough 多边形穿透"))
            if rel.startswith("windows/Tooltip/") and ENSURE_CONTENTS.search(line):
                findings.append(self._diag(ctx, line_no, "Tooltip 禁止调用 ensure_contents()（会污染资源模板）；直接读 vessel.contents"))
            if rel.startswith("game/battle/") and (TELEMETRY_RECORD.search(line) or PRINT_RICH.search(line)):
                findings.append(self._diag(ctx, line_no, "game/battle/ 模拟层只发 BattleEvent，禁止直调 CombatTelemetry.record / print_rich"))
            if rel == "windows/Battle/scripts/battle_hud.gd" and GET_STATE_CALL.search(line):
                findings.append(self._diag(ctx, line_no, "BattleHud 禁止每帧调 get_state() 序列化全量敌人；改读 BattleSim 摘要接口"))
            if BARE_EDITOR_IFACE.search(line) and 'get_singleton("EditorInterface")' not in line:
                findings.append(self._diag(ctx, line_no, '禁止裸写 EditorInterface（导出模板会失败）；改用 Engine.get_singleton("EditorInterface")'))
            if not rel.startswith("game/inventory/grid_base_inventory_system/") and GBIS_SERVICE_NEW.search(line):
                findings.append(self._diag(ctx, line_no, "禁止外部直接 new() GBIS Service；统一走 GBIS 单例"))

        for line_no, line in ctx.code_lines:
            if ADDON_PATH_EXTENDS.search(line):
                findings.append(self._diag(ctx, line_no, '禁止按路径 extends "res://addons/..."（导出构建易失效）'))

        return findings

    def _diag(self, ctx: FileContext, line_no: int, message: str) -> Diagnostic:
        return Diagnostic(ctx.path, line_no, 1, self.id, message, self.severity)

    def _global_diag(self, path: Path, line_no: int, message: str) -> Diagnostic:
        return Diagnostic(path, line_no, 1, self.id, message, self.severity)

    def _check_project_godot(self) -> list[Diagnostic]:
        proj = self._root / "project.godot"
        if not proj.is_file():
            return []
        lines = proj.read_text(encoding="utf-8").splitlines()
        section = ""
        autoload_order: list[tuple[str, str, int]] = []
        display_kv: dict[str, tuple[str, int]] = {}
        for idx, raw in enumerate(lines, 1):
            stripped = raw.strip()
            if not stripped or stripped.startswith(";"):
                continue
            if stripped.startswith("[") and stripped.endswith("]"):
                section = stripped[1:-1]
                continue
            if "=" not in stripped:
                continue
            key, val = stripped.split("=", 1)
            key = key.strip()
            val = val.strip()
            if section == "autoload":
                autoload_order.append((key, val.strip('"').lstrip("*"), idx))
            elif section == "display":
                display_kv[key] = (val, idx)

        findings: list[Diagnostic] = []
        names = [name for name, _, _ in autoload_order]
        if "ModLoader" in names:
            ml_idx = names.index("ModLoader")
            for dependent in ("ModCueRegistrar", "CollectionDB"):
                if dependent in names and names.index(dependent) < ml_idx:
                    findings.append(self._global_diag(proj, 1, f"[autoload] 中 ModLoader 必须排在 {dependent} 之前"))
            for name, script_ref, line_no in autoload_order[:ml_idx]:
                if script_ref.startswith("res://"):
                    target = self._root / script_ref[len("res://"):]
                    if target.is_file() and PRELOAD_BASE_MODS.search(target.read_text(encoding="utf-8", errors="ignore")):
                        findings.append(self._global_diag(proj, line_no, f"ModLoader 之前的 autoload ({name}) 禁止静态 preload res://base_mods/"))

        if display_kv:
            for req_key, req_val in (
                ("window/size/mode", "3"),
                ("window/size/borderless", "true"),
                ("window/size/transparent", "true"),
                ("window/per_pixel_transparency/allowed", "true"),
            ):
                actual = display_kv.get(req_key)
                if actual is not None and actual[0] != req_val:
                    findings.append(self._global_diag(proj, actual[1], f"project.godot [display] {req_key} 必须为 {req_val}（当前 {actual[0]}）"))
            bad_flags = [
                k for k, expected in (
                    ("window/size/resizable", "false"),
                    ("window/size/maximize_disabled", "true"),
                    ("window/size/always_on_top", "true"),
                )
                if display_kv.get(k, ("", 0))[0] == expected
            ]
            if len(bad_flags) >= 2:
                findings.append(self._global_diag(proj, 1, f"project.godot 禁止组合启用冲突窗口标志：{', '.join(bad_flags)}"))
        return findings

    def _check_scenario_registry(self) -> list[Diagnostic]:
        cases_dir = self._root / "tools/scenarios/cases"
        run_gd = self._root / "tools/scenarios/run.gd"
        if not cases_dir.is_dir() or not run_gd.is_file():
            return []
        registered = set(RUN_CASE_PRELOAD_RE.findall(run_gd.read_text(encoding="utf-8")))
        findings: list[Diagnostic] = []
        for case_file in sorted(cases_dir.glob("*.gd")):
            if case_file.name not in registered:
                findings.append(self._global_diag(run_gd, 1, f"情景用例未注册进 tools/scenarios/run.gd CASES：{case_file.name}"))
        return findings

    def _check_container_ids(self) -> list[Diagnostic]:
        ids_file = self._root / "scripts/state/container_ids.gd"
        if not ids_file.is_file():
            return []
        const_map: dict[str, str] = {}
        for line in ids_file.read_text(encoding="utf-8").splitlines():
            m = CONTAINER_CONST_RE.match(line)
            if m:
                const_map[m.group(1)] = m.group(2)
        if not const_map:
            return []
        findings: list[Diagnostic] = []
        for scene_rel, const_name in CONTAINER_SCENES:
            expected = const_map.get(const_name)
            scene_path = self._root / scene_rel
            if not expected or not scene_path.is_file():
                continue
            actual = [
                m.group(1)
                for line in scene_path.read_text(encoding="utf-8").splitlines()
                for m in [SCENE_CONTAINER_RE.match(line)]
                if m
            ]
            if actual != [expected]:
                findings.append(self._global_diag(scene_path, 1, f"container_name 应与 ContainerIds.{const_name} ({expected}) 一致，实际为 {actual}"))
        return findings

    def _check_forbidden_paths(self) -> list[Diagnostic]:
        findings: list[Diagnostic] = []
        yard = self._root / "addons/yard"
        if yard.exists():
            findings.append(self._global_diag(yard, 1, "禁止重新引入已废弃的 addons/yard/"))
        col_dir = self._root / "game/content/Collection"
        if col_dir.is_dir():
            for reg in sorted(col_dir.glob("*_registry.tres")):
                findings.append(self._global_diag(reg, 1, "禁止重新引入 *_registry.tres；官方内容只在 base_mods/core/mod.json 登记"))
        return findings

    def _check_main_scene_no_base_mods(self) -> list[Diagnostic]:
        main_tscn = self._root / "main/Cube/Scenes/main.tscn"
        if not main_tscn.is_file():
            return []
        findings: list[Diagnostic] = []
        for line_no, line in enumerate(main_tscn.read_text(encoding="utf-8").splitlines(), 1):
            if PRELOAD_BASE_MODS.search(line):
                findings.append(self._global_diag(main_tscn, line_no, "启动场景 main.tscn 禁止静态引用 res://base_mods/（会绕过 ModLoader PCK 覆盖）"))
        return findings

    def _check_export_presets(self) -> list[Diagnostic]:
        cfg = self._root / "export_presets.cfg"
        if not cfg.is_file():
            return []
        text = cfg.read_text(encoding="utf-8", errors="ignore")
        findings: list[Diagnostic] = []
        if "binary_format/embed_pck=true" in text:
            findings.append(self._global_diag(cfg, 1, "export_presets.cfg 必须保持 binary_format/embed_pck=false"))
        for line_no, line in enumerate(text.splitlines(), 1):
            if line.strip().startswith("exclude_filter="):
                for req in ("mods/*", "engine_tools/*"):
                    if req not in line:
                        findings.append(self._global_diag(cfg, line_no, f"export_presets.cfg exclude_filter 缺少 {req}"))
        return findings
