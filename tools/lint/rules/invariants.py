"""架构边界、入口约束与项目全局不变量规则。"""

import re
from pathlib import Path

from context import FileContext
from diagnostics import Diagnostic

from .base import Rule, Subrule

CREATE_TIMER = re.compile(r"\bcreate_timer\s*\(")
ADDON_PATH_EXTENDS = re.compile(r"""^\s*extends\s+["']res://addons/""")
SAVE_LOAD_SLOT = re.compile(r"\bSaveManager\.load_slot\s*\(")
BATTLE_BEGIN = re.compile(r"\bbattle\.begin\s*\(|\bBattleManager\.begin\s*\(")
RECEIVER = re.compile(r"\b(\w+)\s*\.\s*(set_locked|_open_window|get_state)\s*\(")
TYPED_NAME = re.compile(r"\b(\w+)\s*:\s*(\w+)\b")
FUNCTION = re.compile(r"^(?:static\s+)?func\s+(\w+)\s*\(")
CLASS_NAME = re.compile(r"^class_name\s+(\w+)")
PANEL_BASE = re.compile(r"^(?:class_name\s+\w+\s+)?extends\s+BaseWindow\b")
OPEN_SELF = re.compile(r"(?<![\w.])(?:self\s*\.\s*)?_open_window\s*\(")
FRAME_METHODS = {"_process", "_physics_process", "update_ui", "update_perf_overlay"}
MOUSE_PASSTHROUGH_FLAG = re.compile(r"\bWINDOW_FLAG_MOUSE_PASSTHROUGH\b")
ENSURE_CONTENTS = re.compile(r"\bensure_contents\s*\(")
TELEMETRY_RECORD = re.compile(r"\bCombatTelemetry\.record\s*\(")
PRINT_RICH = re.compile(r"\bprint_rich\s*\(")
BARE_EDITOR_IFACE = re.compile(r"\bEditorInterface\b")
GBIS_SERVICE_NEW = re.compile(
    r"\b(?:InventoryService|ShopService|MovingItemService|ItemFocusService)\.new\s*\("
)
PRELOAD_BASE_MODS = re.compile(
    r"""(?:preload|ext_resource[^\]]*path=)\s*\(?\s*["']res://base_mods/"""
)
CONTAINER_CONST_RE = re.compile(
    r"""^\s*const\s+(\w+)\s*(?::\s*\w+)?\s*:?=\s*["']([^"']+)["']"""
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
    extensions = frozenset({".gd"})
    subrules = {
        "battle-clock": Subrule("战斗计时使用 BattleClock.wait_ticks()，禁止 create_timer()"),
        "battle-entry": Subrule("BattleManager.begin() 仅允许由 BattleSession 调用"),
        "battle-output": Subrule("战斗模拟层通过 BattleEvent 输出，禁止直调 CombatTelemetry.record 或 print_rich"),
        "hud-frame-snapshot": Subrule("战斗 HUD 每帧刷新时建议读取 BattleSim 摘要，避免 get_state() 全量序列化", "warning"),
        "save-load-entry": Subrule("常规读档须经 GameFlow.request_load_slot()，禁止直调 SaveManager.load_slot()"),
        "panel-entry": Subrule("面板的 _open_window() 仅允许由 PanelManager 与 windows/ 面板调用"),
        "face-lock": Subrule("Face3D.set_locked() 仅由 main/Cube/Scripts/core/ 驱动"),
        "mouse-passthrough": Subrule("禁止用 WINDOW_FLAG_MOUSE_PASSTHROUGH 替代 WindowPassthrough 多边形穿透"),
        "tooltip-readonly": Subrule("Tooltip 禁止调用 ensure_contents()，请直接读 vessel.contents"),
        "gbis-service-creation": Subrule("禁止外部直接 new() GBIS Service，统一走 GBIS 单例"),
        "editor-interface": Subrule('禁止裸写 EditorInterface，请用 Engine.get_singleton("EditorInterface")'),
        "addon-path-extends": Subrule("按路径继承 addons 脚本可能影响导出，请核对导出资源", "warning"),
        "mod-loader-order": Subrule("ContentDB 应先于 ModLoader，ModLoader 应先于依赖它的单例加载"),
        "autoload-base-mods": Subrule("ModLoader 之前的单例禁止静态加载 base_mods"),
        "window-defaults": Subrule("窗口模式与无边框设置偏离桌面默认值", "warning"),
        "window-transparency": Subrule("桌面窗口必须支持透明显示"),
        "window-flags": Subrule("禁止组合启用冲突窗口标志"),
        "scenario-registration": Subrule("情景用例必须注册进 tools/scenarios/run.gd CASES"),
        "container-id": Subrule("场景的 container_name 应与 ContainerIds 一致"),
        "startup-base-mods": Subrule("启动场景禁止静态引用 res://base_mods/，避免绕过 ModLoader PCK 覆盖"),
        "export-embed-pck": Subrule("export_presets.cfg 必须保持 binary_format/embed_pck=false"),
        "export-excludes": Subrule("导出时必须排除 mods/* 和 engine_tools/*"),
    }

    def __init__(self, root: Path) -> None:
        self._root = root.resolve()

    def check_global(self) -> list[Diagnostic]:
        findings: list[Diagnostic] = []
        findings.extend(self._check_project_godot())
        findings.extend(self._check_scenario_registry())
        findings.extend(self._check_container_ids())
        findings.extend(self._check_main_scene_no_base_mods())
        findings.extend(self._check_export_presets())
        return findings

    def _diag(self, key: str, path: Path, line: int, detail: str = "") -> Diagnostic:
        check = self.subrules[key]
        message = check.description + (f"（{detail}）" if detail else "")
        return Diagnostic(path, line, 1, key, message, check.severity)

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        rel = ctx.relative or ""
        checks = [
            (MOUSE_PASSTHROUGH_FLAG, "mouse-passthrough"),
            (BARE_EDITOR_IFACE, "editor-interface"),
        ]
        if rel.startswith("game/battle/"):
            checks.extend([
                (CREATE_TIMER, "battle-clock"),
                (TELEMETRY_RECORD, "battle-output"),
                (PRINT_RICH, "battle-output"),
            ])
        if rel != "game/flow/game_flow.gd" and not rel.startswith("scripts/test_api/"):
            checks.append((SAVE_LOAD_SLOT, "save-load-entry"))
        if rel != "game/battle/runtime/battle_session.gd":
            checks.append((BATTLE_BEGIN, "battle-entry"))
        if rel.startswith("windows/Tooltip/"):
            checks.append((ENSURE_CONTENTS, "tooltip-readonly"))
        if not rel.startswith("game/inventory/grid_base_inventory_system/"):
            checks.append((GBIS_SERVICE_NEW, "gbis-service-creation"))

        findings = []
        for number, line in ctx.masked_code_lines:
            for pattern, key in checks:
                if pattern.search(line):
                    findings.append(self._diag(key, ctx.path, number))
            if line.lstrip().startswith("extends") and ADDON_PATH_EXTENDS.match(ctx.lines[number - 1]):
                findings.append(self._diag("addon-path-extends", ctx.path, number))
        findings.extend(self._check_receivers(ctx, rel))
        return findings

    def _check_receivers(self, ctx: FileContext, rel: str) -> list[Diagnostic]:
        """同名方法仅检查可辨认的接收者，显式类型优先于惯用变量名。"""
        if not any(name in ctx.source for name in ("set_locked", "_open_window", "get_state")):
            return []
        class_name = next((m[1] for _, s in ctx.masked_code_lines if (m := CLASS_NAME.match(s))), "")
        allow_panel = rel.startswith("windows/") or class_name == "PanelManager"
        panel = not allow_panel and any(PANEL_BASE.match(s) for _, s in ctx.masked_code_lines)
        allow_lock = rel.startswith("main/Cube/Scripts/core/")
        hud = class_name == "BattleHud" or rel == "windows/Battle/scripts/battle_hud.gd"
        fields: dict[str, str] = {}
        locals_: dict[str, str] = {}
        method = ""
        findings = []
        for number, line in ctx.masked_code_lines:
            if line and not line[0].isspace():
                match = FUNCTION.match(line)
                method = match[1] if match else ""
                locals_.clear()
            scope = locals_ if method else fields
            scope.update(TYPED_NAME.findall(line))
            if panel and not FUNCTION.match(line) and OPEN_SELF.search(line):
                findings.append(self._diag("panel-entry", ctx.path, number))
            for call in RECEIVER.finditer(line):
                name, action = call.groups()
                kind = locals_.get(name, fields.get(name))
                key = None
                if action == "set_locked" and not allow_lock:
                    if kind == "Face3D" or (not kind and name.lstrip("_") in {"face", "cube_face"}):
                        key = "face-lock"
                elif action == "_open_window" and not allow_panel:
                    if (kind and kind.endswith("Window")) or (not kind and name.lstrip("_") in {"panel", "window"}):
                        key = "panel-entry"
                elif action == "get_state" and hud and method in FRAME_METHODS:
                    if kind == "BattleSim" or (not kind and name.lstrip("_") in {"game", "sim", "battle_sim"}):
                        key = "hud-frame-snapshot"
                if key:
                    findings.append(self._diag(key, ctx.path, number))
        return findings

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
            if "ContentDB" in names and names.index("ContentDB") > ml_idx:
                line = autoload_order[names.index("ContentDB")][2]
                findings.append(self._diag("mod-loader-order", proj, line, "ContentDB"))
            for dependent in ("ModCueRegistrar", "CollectionDB"):
                if dependent in names and names.index(dependent) < ml_idx:
                    line = autoload_order[names.index(dependent)][2]
                    findings.append(self._diag("mod-loader-order", proj, line, dependent))
            for name, script_ref, line_no in autoload_order[:ml_idx]:
                if script_ref.startswith("res://"):
                    target = self._root / script_ref[len("res://"):]
                    if target.is_file() and PRELOAD_BASE_MODS.search(target.read_text(encoding="utf-8", errors="ignore")):
                        findings.append(self._diag("autoload-base-mods", proj, line_no, name))

        if display_kv:
            for req_key, req_val, rule in (
                ("window/size/mode", "3", "window-defaults"),
                ("window/size/borderless", "true", "window-defaults"),
                ("window/size/transparent", "true", "window-transparency"),
                ("window/per_pixel_transparency/allowed", "true", "window-transparency"),
            ):
                actual = display_kv.get(req_key)
                if actual is not None and actual[0] != req_val:
                    detail = f"{req_key} 预期 {req_val}，当前 {actual[0]}"
                    findings.append(self._diag(rule, proj, actual[1], detail))
            bad_flags = [
                k for k, expected in (
                    ("window/size/resizable", "false"),
                    ("window/size/maximize_disabled", "true"),
                    ("window/size/always_on_top", "true"),
                )
                if display_kv.get(k, ("", 0))[0] == expected
            ]
            if len(bad_flags) >= 2:
                findings.append(self._diag("window-flags", proj, display_kv[bad_flags[0]][1], ", ".join(bad_flags)))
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
                findings.append(self._diag("scenario-registration", run_gd, 1, case_file.name))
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
        findings: list[Diagnostic] = []
        for scene_rel, const_name in CONTAINER_SCENES:
            expected = const_map.get(const_name)
            scene_path = self._root / scene_rel
            if not scene_path.is_file():
                continue
            if not expected:
                findings.append(self._diag("container-id", ids_file, 1, f"缺少常量 {const_name}"))
                continue
            actual = [
                m.group(1)
                for line in scene_path.read_text(encoding="utf-8").splitlines()
                for m in [SCENE_CONTAINER_RE.match(line)]
                if m
            ]
            if actual != [expected]:
                detail = f"{const_name} 预期 {expected}，实际 {actual}"
                findings.append(self._diag("container-id", scene_path, 1, detail))
        return findings

    def _check_main_scene_no_base_mods(self) -> list[Diagnostic]:
        main_tscn = self._root / "main/Cube/Scenes/main.tscn"
        if not main_tscn.is_file():
            return []
        findings: list[Diagnostic] = []
        for line_no, line in enumerate(main_tscn.read_text(encoding="utf-8").splitlines(), 1):
            if PRELOAD_BASE_MODS.search(line):
                findings.append(self._diag("startup-base-mods", main_tscn, line_no))
        return findings

    def _check_export_presets(self) -> list[Diagnostic]:
        cfg = self._root / "export_presets.cfg"
        if not cfg.is_file():
            return []
        text = cfg.read_text(encoding="utf-8", errors="ignore")
        findings: list[Diagnostic] = []
        for line_no, line in enumerate(text.splitlines(), 1):
            key, _, value = line.partition("=")
            if key.strip() == "binary_format/embed_pck" and value.strip() == "true":
                findings.append(self._diag("export-embed-pck", cfg, line_no))
            if key.strip() == "exclude_filter":
                filters = {s.strip() for s in value.strip().strip('"').split(",")}
                for req in ("mods/*", "engine_tools/*"):
                    if req not in filters:
                        findings.append(self._diag("export-excludes", cfg, line_no, f"缺少 {req}"))
        return findings
