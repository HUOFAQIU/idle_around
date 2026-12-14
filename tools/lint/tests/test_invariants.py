"""项目不变量分项检查及命令行回归测试。"""

import io
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import runner
from rules import ProjectInvariantsRule


class InvariantTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.rule = ProjectInvariantsRule(self.root)

    def write(self, rel, source):
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source, encoding="utf-8")
        return path

    def check(self, rel, source):
        return self.rule.check(self.root / rel, source, self.root)

    def cli(self, *args):
        output = io.StringIO()
        with redirect_stdout(output), redirect_stderr(output):
            code = runner.main(["--root", str(self.root), *args])
        return code, output.getvalue()

    def test_distinguishes_receivers_and_function_scopes(self):
        src = (
            "func open(target: BaseWindow, side: Face3D):\n"
            "    target._open_window()\n"
            "    side.set_locked(true)\n"
            "func unrelated(target: Tool, face: Chest):\n"
            "    target._open_window()\n"
            "    face.set_locked(true)\n"
            "    chest.set_locked(true)\n"
            "    side.set_locked(true)\n"
            "func set_locked(locked: bool): pass\n"
            "func _open_window(): pass\n"
            "func lock():\n"
            "    face.set_locked(true)\n"
        )
        found = self.check("scripts/other.gd", src)
        self.assertEqual([(d.rule_id, d.line) for d in found], [
            ("panel-entry", 2), ("face-lock", 3), ("face-lock", 12),
        ])
        manager = "class_name PanelManager\nfunc open(panel: BaseWindow):\n    panel._open_window()"
        self.assertEqual(self.check("main/ui/panels.gd", manager), [])
        panel = "extends BaseWindow\nfunc show_panel():\n    _open_window()"
        self.assertEqual(self.check("scripts/a.gd", panel)[0].rule_id, "panel-entry")
        self.assertEqual(self.check("windows/a.gd", panel), [])
        self.assertEqual(self.check("main/Cube/Scripts/core/main.gd", "face.set_locked(true)"), [])

    def test_only_frame_reads_of_battle_state_warn(self):
        src = (
            "var _game: BattleSim\n"
            "func update_ui(dt):\n"
            "    _game.get_state()\n"
            "    widget.get_state()\n"
            "func _process(dt):\n"
            "    _game.get_state()\n"
            "func on_save():\n"
            "    _game.get_state()\n"
        )
        found = self.check("windows/Battle/scripts/battle_hud.gd", src)
        self.assertEqual([(d.rule_id, d.severity, d.line) for d in found], [
            ("hud-frame-snapshot", "warning", 3), ("hud-frame-snapshot", "warning", 6),
        ])

    def test_protected_entry_points(self):
        cases = [
            ("game/battle/actor.gd", "print_rich(value)", "battle-output"),
            ("game/battle/actor.gd", "CombatTelemetry.record(e)", "battle-output"),
            ("game/a.gd", "battle.begin()", "battle-entry"),
            ("game/a.gd", "BattleManager.begin()", "battle-entry"),
            ("main/a.gd", "WINDOW_FLAG_MOUSE_PASSTHROUGH", "mouse-passthrough"),
            ("main/a.gd", "EditorInterface.get_base_control()", "editor-interface"),
            ("windows/Tooltip/a.gd", "vessel.ensure_contents()", "tooltip-readonly"),
        ]
        for path, src, key in cases:
            with self.subTest(src=src):
                self.assertEqual([(d.rule_id, d.severity) for d in self.check(path, src)], [(key, "error")])
        for service in ("Inventory", "Shop", "MovingItem", "ItemFocus"):
            src = f"{service}Service.new()"
            self.assertEqual(self.check("windows/a.gd", src)[0].rule_id, "gbis-service-creation")
            self.assertEqual(self.check("game/inventory/grid_base_inventory_system/a.gd", src), [])
        self.assertEqual(self.check("game/battle/runtime/battle_session.gd", "battle.begin()"), [])

    def test_global_ids_and_severities(self):
        self.write("project.godot", (
            '[autoload]\nCollectionDB="*res://scripts/a.gd"\nModLoader="*res://mod.gd"\n'
            '[display]\nwindow/size/mode=1\nwindow/size/transparent=false\n'
            'window/size/resizable=false\nwindow/size/always_on_top=true\n'
        ))
        self.write("scripts/a.gd", 'const A = preload("res://base_mods/a.tres")')
        self.write("main/Cube/Scenes/main.tscn", '[ext_resource path="res://base_mods/a.tres"]')
        self.write("export_presets.cfg", 'binary_format/embed_pck=true\nexclude_filter="base_mods/*,engine_tools/*"')
        self.write("tools/scenarios/cases/a.gd", "")
        self.write("tools/scenarios/run.gd", "const CASES = []")
        findings = self.rule.check_global()
        self.assertCountEqual([d.rule_id for d in findings], [
            "mod-loader-order", "autoload-base-mods", "window-defaults", "window-transparency",
            "window-flags", "startup-base-mods", "export-excludes", "export-embed-pck", "scenario-registration",
        ])
        self.assertEqual([d.rule_id for d in findings if d.severity != "error"], ["window-defaults"])

    def test_container_id_reads_constant_and_detects_drift(self):
        self.write("scripts/state/container_ids.gd", 'const SHOP := "store"')
        self.write("windows/Shop/shop_window.tscn", 'container_name = "store"')
        self.assertEqual(self.rule.check_global(), [])
        self.write("scripts/state/container_ids.gd", 'const SHOP := "new_store"')
        self.assertEqual([d.rule_id for d in self.rule.check_global()], ["container-id"])

    def test_filter_skip_and_strict(self):
        self.write("game/battle/a.gd", 'extends "res://addons/tool.gd"\ncreate_timer(1)\n')
        args = ("--rule", "project-invariants", "--skip-rule", "battle-clock")
        code, result = self.cli(*args)
        self.assertEqual(code, 0)
        self.assertIn("[addon-path-extends]", result)
        self.assertNotIn("[battle-clock]", result)
        self.assertEqual(self.cli(*args, "--strict")[0], 1)
        code, result = self.cli("--rule", "battle-clock")
        self.assertEqual(code, 1)
        self.assertIn("[battle-clock]", result)
        self.assertNotIn("[addon-path-extends]", result)
        self.assertEqual(self.cli("--skip-rule", "unknown")[0], 2)

    def test_allowlist_cannot_hide_sibling_errors(self):
        self.write("game/battle/a.gd", "create_timer(1)\nSaveManager.load_slot(0)\n")
        allow = self.write("allowlist.toml", (
            '[[allow]]\nrule="battle-clock"\npath="game/battle/a.gd"\n'
            'reason="test"\nexpires="2099-01-01"\n'
        ))
        with patch.object(runner, "ALLOWLIST_PATH", allow):
            code, result = self.cli("--rule", "project-invariants")
            self.assertEqual(code, 1)
            self.assertIn("[save-load-entry]", result)
            self.assertNotIn("[battle-clock]", result)
            self.assertNotIn("allowlist-invalid", result)
            allow.write_text(allow.read_text(encoding="utf-8").replace("battle-clock", "project-invariants"), encoding="utf-8")
            self.assertIn("[allowlist-invalid]", self.cli("--rule", "project-invariants")[1])
