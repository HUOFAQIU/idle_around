"""lint 规则的单元测试。"""

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from boundaries import DependencyBoundaryRule
from lexer import code_lines, iter_comments
from rules import (
    FileAccessBoundaryRule,
    InlineColorRule,
    ModPathRule,
    NoCommentsRule,
    ProjectInvariantsRule,
    ResourceNameRule,
    build_rules,
)


class LexerTest(unittest.TestCase):
    def test_hash_in_strings_is_not_comment(self) -> None:
        source = 'var a := "# TODO"\nvar b := \'#\'\n# real\n'
        comments = list(iter_comments(source))
        self.assertEqual([(item.line, item.text) for item in comments], [(3, "# real")])

    def test_triple_quoted_string(self) -> None:
        source = 'var a := """\n# not a comment\n"""\n# real\n'
        comments = list(iter_comments(source))
        self.assertEqual([(item.line, item.text) for item in comments], [(4, "# real")])

    def test_escaped_quote(self) -> None:
        source = 'var a := "quote \\" # not comment"\n# real\n'
        comments = list(iter_comments(source))
        self.assertEqual([(item.line, item.text) for item in comments], [(2, "# real")])

    def test_code_lines_strips_comment(self) -> None:
        lines = code_lines("var a := 1 # note\n")
        self.assertEqual(lines, [(1, "var a := 1 ")])


class NoCommentsRuleTest(unittest.TestCase):
    def setUp(self) -> None:
        self.rule = NoCommentsRule()

    def check(self, source: str, path: str = "scripts/example.gd") -> list:
        return self.rule.check(Path(path), source, Path("."))

    def test_flags_plain_comment(self) -> None:
        self.assertEqual(len(self.check("# 这里说明数据流\n")), 1)

    def test_flags_doc_comment_outside_inspector(self) -> None:
        self.assertEqual(len(self.check("## 类说明\nvar value\n")), 1)

    def test_flags_region(self) -> None:
        self.assertEqual(len(self.check("#region 查询\n")), 1)

    def test_flags_trailing_comment(self) -> None:
        self.assertEqual(len(self.check("var a := 1 # 说明\n")), 1)

    def test_allows_inspector_doc(self) -> None:
        source = "## Inspector 说明\n@export var value: int\n"
        self.assertEqual(self.check(source), [])

    def test_allows_inspector_doc_on_export_range(self) -> None:
        source = "## 范围说明\n@export_range(0, 10) var value: int\n"
        self.assertEqual(self.check(source), [])

    def test_allows_inline_inspector_doc(self) -> None:
        source = "@export var value: int ## 行尾说明\n"
        self.assertEqual(self.check(source), [])

    def test_flags_inline_plain_comment_on_export(self) -> None:
        source = "@export var value: int # 普通注释\n"
        self.assertEqual(len(self.check(source)), 1)

    def test_allows_provenance(self) -> None:
        self.assertEqual(self.check("## @meta_license: MIT\n"), [])

    def test_allows_why_and_invariant_contract_notes(self) -> None:
        self.assertEqual(self.check("# why: DWM 延迟 3 帧收缩防残影\n"), [])
        self.assertEqual(self.check("# invariant: advance_status 必须在 advance_charge 之后\n"), [])

    def test_flags_overlong_or_empty_contract_note(self) -> None:
        self.assertEqual(len(self.check("# why:\n")), 1)
        self.assertEqual(len(self.check("# why: " + "x" * 120 + "\n")), 1)

    def test_ignores_comment_in_string(self) -> None:
        self.assertEqual(self.check('var text := "# TODO"\n'), [])

    def test_ignores_generated_file(self) -> None:
        self.assertEqual(
            self.check("## AUTO-GENERATED\n", "godot_gas/gameplay_tags.gd"), []
        )


class ResourceNameRuleTest(unittest.TestCase):
    def setUp(self) -> None:
        self.rule = ResourceNameRule()

    def test_flags_chinese_name(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.tres"),
            'resource_name = "中文名"\n',
            Path("."),
        )
        self.assertEqual(len(findings), 1)

    def test_allows_english_name(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.tres"),
            'resource_name = "Example"\n',
            Path("."),
        )
        self.assertEqual(findings, [])

    def test_ignores_comment_in_gd(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.gd"),
            '# resource_name = "中文名"\n',
            Path("."),
        )
        self.assertEqual(findings, [])


class FileAccessBoundaryRuleTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.rule = FileAccessBoundaryRule()

    def test_flags_outside_allowed_dirs(self) -> None:
        path = self.root / "scripts/example.gd"
        findings = self.rule.check(
            path, "var file := FileAccess.open(path, FileAccess.READ)\n", self.root
        )
        self.assertEqual(len(findings), 1)

    def test_allows_save_dir(self) -> None:
        path = self.root / "scripts/save/example.gd"
        findings = self.rule.check(
            path, "var file := FileAccess.open(path, FileAccess.READ)\n", self.root
        )
        self.assertEqual(findings, [])

    def test_allows_modkit(self) -> None:
        path = self.root / "engine_tools/modkit/example.gd"
        findings = self.rule.check(
            path, "var file := FileAccess.open(path, FileAccess.READ)\n", self.root
        )
        self.assertEqual(findings, [])

    def test_ignores_comment(self) -> None:
        path = self.root / "scripts/example.gd"
        findings = self.rule.check(
            path, "# FileAccess 只允许在存档层\n", self.root
        )
        self.assertEqual(findings, [])

    def test_ignores_string_literal(self) -> None:
        path = self.root / "scripts/example.gd"
        findings = self.rule.check(
            path, 'var msg := "FileAccess failed"\n', self.root
        )
        self.assertEqual(findings, [])


class ModPathRuleTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.rule = ModPathRule()

    def test_flags_root_literal(self) -> None:
        path = self.root / "scripts/example.gd"
        findings = self.rule.check(
            path, 'const MODS_DIR := "user://mods"\n', self.root
        )
        self.assertEqual(len(findings), 1)

    def test_flags_format_literal(self) -> None:
        path = self.root / "scripts/example.gd"
        findings = self.rule.check(
            path, 'return "res://base_mods/%s/" % mod_id\n', self.root
        )
        self.assertEqual(len(findings), 1)

    def test_allows_specific_resource(self) -> None:
        path = self.root / "scripts/example.gd"
        findings = self.rule.check(
            path,
            'const EFFECT := preload("res://base_mods/core/effects/burn.tres")\n',
            self.root,
        )
        self.assertEqual(findings, [])

    def test_allows_canonical_file(self) -> None:
        path = self.root / "scripts/mod/mod_paths.gd"
        findings = self.rule.check(
            path, 'const MODS_DIR := "user://mods"\n', self.root
        )
        self.assertEqual(findings, [])

    def test_allows_modkit(self) -> None:
        path = self.root / "engine_tools/modkit/pack.gd"
        findings = self.rule.check(
            path, 'const MODS_DIR := "user://mods"\n', self.root
        )
        self.assertEqual(findings, [])

    def test_ignores_comment(self) -> None:
        path = self.root / "scripts/example.gd"
        findings = self.rule.check(
            path, '# 路径是 "user://mods"\n', self.root
        )
        self.assertEqual(findings, [])


class InlineColorRuleTest(unittest.TestCase):
    def setUp(self) -> None:
        self.rule = InlineColorRule()

    def test_allows_named_constant(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.gd"),
            "const BG : Color = Color(0.1, 0.1, 0.1, 1.0)\n",
            Path("."),
        )
        self.assertEqual(findings, [])

    def test_flags_assignment(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.gd"),
            "style.bg_color = Color(0.1, 0.1, 0.1, 1.0)\n",
            Path("."),
        )
        self.assertEqual(len(findings), 1)

    def test_flags_call_argument(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.gd"),
            "draw_rect(rect, Color(0.1, 0.1, 0.1, 1.0), true)\n",
            Path("."),
        )
        self.assertEqual(len(findings), 1)

    def test_allows_copy_constructor(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.gd"),
            "style.bg_color = Color(style.bg_color, 1.0)\n",
            Path("."),
        )
        self.assertEqual(findings, [])

    def test_allows_export_default(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.gd"),
            '@export var accent: Color = Color("#4fb8ff")\n',
            Path("."),
        )
        self.assertEqual(findings, [])

    def test_allows_export_variant_default(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.gd"),
            '@export_color_no_alpha var accent: Color = Color("#4fb8ff")\n',
            Path("."),
        )
        self.assertEqual(findings, [])

    def test_flags_hex_color_in_assignment(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.gd"),
            'style.bg_color = Color("#4fb8ff")\n',
            Path("."),
        )
        self.assertEqual(len(findings), 1)

    def test_ignores_color_in_string_literal(self) -> None:
        findings = self.rule.check(
            Path("scripts/example.gd"),
            'var msg := "Color(1, 0, 0)"\n',
            Path("."),
        )
        self.assertEqual(findings, [])


class DependencyBoundaryRuleTest(unittest.TestCase):
    CONFIG = """
[[layer]]
name = "domain"
paths = ["game/"]
reads = ["scripts/config/game_colors.gd"]

[[layer]]
name = "content-def"
paths = ["game/content/"]
reads = ["scripts/"]

[[layer]]
name = "script"
paths = ["scripts/"]
reads = []
"""

    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        (self.root / "project.godot").write_text(
            '[autoload]\n\nWarehouse="*res://scripts/state/warehouse.gd"\n',
            encoding="utf-8",
        )
        self.config = self.root / "boundaries.toml"
        self.config.write_text(self.CONFIG, encoding="utf-8")
        self.write("scripts/state/warehouse.gd", "")
        self.write("scripts/soul.gd", "class_name SoulData\n")
        self.write("scripts/config/game_colors.gd", "")
        self.rule = DependencyBoundaryRule(self.root, self.config)

    def write(self, relative: str, source: str) -> Path:
        path = self.root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source, encoding="utf-8")
        return path

    def check(self, relative: str, source: str) -> list:
        path = self.write(relative, source)
        return self.rule.check(path, source, self.root)

    def test_flags_res_literal_across_layers(self) -> None:
        findings = self.check(
            "game/battle/a.gd",
            'const W := preload("res://scripts/state/warehouse.gd")\n',
        )
        self.assertEqual(len(findings), 1)
        self.assertIn("scripts/state/warehouse.gd", findings[0].message)

    def test_flags_class_reference_across_layers(self) -> None:
        findings = self.check("game/battle/a.gd", "var soul: SoulData\n")
        self.assertEqual(len(findings), 1)
        self.assertIn("scripts/soul.gd", findings[0].message)

    def test_flags_autoload_reference(self) -> None:
        findings = self.check(
            "game/battle/a.gd", "Warehouse.add_item(null)\n"
        )
        self.assertEqual(len(findings), 1)
        self.assertIn("scripts/state/warehouse.gd", findings[0].message)

    def test_allows_same_layer(self) -> None:
        findings = self.check(
            "game/battle/a.gd",
            'const B := preload("res://game/battle/b.gd")\n',
        )
        self.assertEqual(findings, [])

    def test_allows_declared_target(self) -> None:
        findings = self.check(
            "game/battle/a.gd",
            'const C := preload("res://scripts/config/game_colors.gd")\n',
        )
        self.assertEqual(findings, [])

    def test_allows_unconfigured_target(self) -> None:
        findings = self.check(
            "game/battle/a.gd",
            'const A := preload("res://assets/icon.png")\n',
        )
        self.assertEqual(findings, [])

    def test_longest_prefix_wins(self) -> None:
        findings = self.check(
            "game/content/a.gd",
            'const W := preload("res://scripts/soul.gd")\n',
        )
        self.assertEqual(findings, [])

    def test_flags_unassigned_source(self) -> None:
        findings = self.check("other/a.gd", "")
        self.assertEqual(len(findings), 1)
        self.assertIn("不属于任何层", findings[0].message)

    def test_ignores_class_name_in_string(self) -> None:
        findings = self.check(
            "game/battle/a.gd", 'var label := "SoulData"\n'
        )
        self.assertEqual(findings, [])

    def test_one_diagnostic_per_target(self) -> None:
        findings = self.check(
            "game/battle/a.gd",
            'const A := preload("res://scripts/soul.gd")\n'
            'const B := preload("res://scripts/soul.gd")\n',
        )
        self.assertEqual(len(findings), 1)
        self.assertIn("2 处引用", findings[0].message)

    def test_rejects_legacy_autoload_section(self) -> None:
        self.config.write_text(
            self.CONFIG + '\n[autoload]\nWarehouse = "scripts/state/warehouse.gd"\n',
            encoding="utf-8",
        )
        rule = DependencyBoundaryRule(self.root, self.config)
        findings = rule.check_global()
        self.assertEqual(len(findings), 1)
        self.assertIn("[autoload]", findings[0].message)

    def test_autoload_follows_project_godot_path(self) -> None:
        (self.root / "project.godot").write_text(
            '[autoload]\n\nWarehouse="*res://game/warehouse.gd"\n',
            encoding="utf-8",
        )
        rule = DependencyBoundaryRule(self.root, self.config)
        path = self.write("game/battle/a.gd", "Warehouse.add_item(null)\n")
        findings = rule.check(path, "Warehouse.add_item(null)\n", self.root)
        self.assertEqual(findings, [])


class ProjectInvariantsRuleTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.rule = ProjectInvariantsRule(self.root)

    def write(self, relative: str, source: str) -> Path:
        path = self.root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source, encoding="utf-8")
        return path

    def check(self, relative: str, source: str) -> list:
        path = self.write(relative, source)
        return self.rule.check(path, source, self.root)

    def test_flags_create_timer_in_battle(self) -> None:
        self.assertEqual(len(self.check("game/battle/a.gd", "get_tree().create_timer(1.0)\n")), 1)
        self.assertEqual(self.check("windows/a.gd", "get_tree().create_timer(1.0)\n"), [])

    def test_flags_direct_save_load_slot_outside_game_flow(self) -> None:
        self.assertEqual(len(self.check("windows/a.gd", "SaveManager.load_slot(0)\n")), 1)
        self.assertEqual(self.check("game/flow/game_flow.gd", "SaveManager.load_slot(0)\n"), [])
        self.assertEqual(self.check("scripts/test_api/save.gd", "SaveManager.load_slot(0)\n"), [])

    def test_flags_ensure_contents_in_tooltip(self) -> None:
        self.assertEqual(len(self.check("windows/Tooltip/a.gd", "vessel.ensure_contents()\n")), 1)
        self.assertEqual(self.check("game/a.gd", "vessel.ensure_contents()\n"), [])

    def test_flags_bare_editor_interface_but_allows_engine_singleton(self) -> None:
        self.assertEqual(len(self.check("scripts/a.gd", "EditorInterface.get_base_control()\n")), 1)
        self.assertEqual(
            self.check("scripts/a.gd", 'var ed = Engine.get_singleton("EditorInterface")\n'),
            [],
        )

    def test_flags_extends_addons_path(self) -> None:
        self.assertEqual(
            len(self.check("scripts/a.gd", 'extends "res://addons/foo/bar.gd"\n')),
            1,
        )

    def test_global_checks_autoload_order_and_scenario_registration(self) -> None:
        self.write(
            "project.godot",
            '[autoload]\nModCueRegistrar="*res://scripts/a.gd"\nModLoader="*res://scripts/b.gd"\n',
        )
        self.write("tools/scenarios/cases/unregistered.gd", "extends ScenarioCase\n")
        self.write("tools/scenarios/run.gd", "const CASES: Array[GDScript] = []\n")
        findings = self.rule.check_global()
        messages = [f.message for f in findings]
        self.assertTrue(any("ModLoader" in m for m in messages))
        self.assertTrue(any("unregistered.gd" in m for m in messages))

    def test_rule_budget_stays_within_limit(self) -> None:
        repo_root = Path(__file__).resolve().parents[3]
        rules = build_rules(repo_root)
        self.assertLessEqual(len(rules), 10)


if __name__ == "__main__":
    unittest.main()
