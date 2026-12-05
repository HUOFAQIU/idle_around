"""runner 与 allowlist / FileContext 测试。"""

import sys
import tempfile
import unittest
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import runner
from context import FileContext
from diagnostics import Diagnostic


class AllowlistTest(unittest.TestCase):
    def test_single_entry_matches_multiple_diagnostics(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            target = root / "scripts" / "foo.gd"
            target.parent.mkdir(parents=True)
            target.write_text("", encoding="utf-8")

            entry = runner.AllowEntry(
                rule="no-comments",
                path="scripts/*.gd",
                reason="legacy",
                expires=date.today() + timedelta(days=30),
            )
            diags = [
                Diagnostic(target, 1, 1, "no-comments", "first"),
                Diagnostic(target, 2, 1, "no-comments", "second"),
            ]
            kept = runner._apply_allowlist(diags, [entry], root, report_unused=True)
            self.assertEqual(kept, [])
            self.assertTrue(entry.used)

    def test_unknown_rule_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            allow_path = Path(tmp) / "allowlist.toml"
            future = (date.today() + timedelta(days=30)).isoformat()
            allow_path.write_text(
                f'[[allow]]\nrule = "typo-rule"\npath = "scripts/a.gd"\n'
                f'reason = "test"\nexpires = "{future}"\n',
                encoding="utf-8",
            )
            entries, errors = runner._load_allowlist(
                known_rules={"no-comments"}, allowlist_path=allow_path
            )
            self.assertEqual(entries, [])
            self.assertEqual(len(errors), 1)
            self.assertEqual(errors[0].rule_id, "allowlist-invalid")


class FileContextTest(unittest.TestCase):
    def test_caches_lines_and_comments(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            target = root / "scripts" / "demo.gd"
            target.parent.mkdir(parents=True)
            target.write_text("var x := 1 # comment\n", encoding="utf-8")

            ctx, err = FileContext.from_path(target, root)
            self.assertIsNone(err)
            assert ctx is not None
            self.assertEqual(ctx.relative, "scripts/demo.gd")
            self.assertIs(ctx.comments, ctx.comments)
            self.assertIs(ctx.code_lines, ctx.code_lines)
            self.assertEqual(len(ctx.comments), 1)




class LexerAndBoundaryPhase2Test(unittest.TestCase):
    def test_raw_string_and_multiline_masking(self) -> None:
        import lexer

        src = (
            'var a := r"C:\\" # trailing\n'
            'var b := """\n'
            'SecretWindow # inside triple\n'
            '"""\n'
            'var c := RealClass\n'
        )
        comments = list(lexer.iter_comments(src))
        self.assertEqual([c.line for c in comments], [1])
        masked = dict(lexer.masked_code_lines(src))
        self.assertNotIn("SecretWindow", masked[3])
        self.assertIn("RealClass", masked[5])

    def test_boundary_ignores_multiline_string_and_flags_duplicate_class(self) -> None:
        from boundaries import DependencyBoundaryRule

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "project.godot").write_text("[autoload]\n", encoding="utf-8")
            (root / "windows").mkdir()
            (root / "game").mkdir()
            (root / "windows" / "win.gd").write_text(
                "class_name SecretWindow\n", encoding="utf-8"
            )
            (root / "game" / "dup.gd").write_text(
                "class_name SecretWindow\n", encoding="utf-8"
            )
            (root / "game" / "ok.gd").write_text(
                'var s := """\nSecretWindow\n"""\n', encoding="utf-8"
            )
            cfg = root / "boundaries.toml"
            cfg.write_text(
                '[[layer]]\nname = "windows"\npaths = ["windows/"]\nreads = ["game/"]\n'
                '[[layer]]\nname = "domain"\npaths = ["game/"]\nreads = []\n',
                encoding="utf-8",
            )
            rule = DependencyBoundaryRule(root, config_path=cfg)
            diags = rule.check(
                root / "game" / "ok.gd",
                (root / "game" / "ok.gd").read_text(encoding="utf-8"),
                root,
            )
            messages = [d.message for d in diags]
            self.assertTrue(any("class_name 重复定义" in m for m in messages))
            self.assertFalse(any("domain 层不能读 windows 层" in m for m in messages))




class ConfigPhase3Test(unittest.TestCase):
    def test_load_custom_lint_toml(self) -> None:
        from config import load_config
        from rules import FileAccessBoundaryRule

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cfg_path = root / "lint.toml"
            cfg_path.write_text(
                '[scan]\nfirst_party_roots = ["scripts"]\n'
                '[file_access]\nallowed_prefixes = ["game/custom/"]\n',
                encoding="utf-8",
            )
            cfg = load_config(cfg_path)
            self.assertEqual(cfg.first_party_roots, ("scripts",))
            rule = FileAccessBoundaryRule(cfg)
            target = root / "game" / "custom" / "io.gd"
            target.parent.mkdir(parents=True)
            diags = rule.check(target, "var f := FileAccess.open('a', 1)\n", root)
            self.assertEqual(diags, [])




class Phase4ReferencesAndCliTest(unittest.TestCase):
    def test_broken_res_path_flags_missing_and_allows_existing_or_mods(self) -> None:
        from rules import BrokenResPathRule

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "scripts").mkdir()
            (root / "scripts" / "real.gd").write_text("", encoding="utf-8")
            gd = root / "scripts" / "demo.gd"
            gd_src = (
                'const A = preload("res://scripts/real.gd")\n'
                'const B = preload("res://scripts/deleted.gd")\n'
                'const C = load("res://mods/ext_mod/a.tres")\n'
                'const D = preload(\n\t"res://scripts/multiline_missing.gd"\n)\n'
                'var e = ResourceLoader.load("res://scripts/multi_arg_missing.gd", "", ResourceLoader.CACHE_MODE_IGNORE)\n'
            )
            rule = BrokenResPathRule()
            diags = rule.check(gd, gd_src, root)
            self.assertEqual(len(diags), 3)
            self.assertIn("res://scripts/deleted.gd", diags[0].message)
            self.assertIn("res://scripts/multiline_missing.gd", diags[1].message)
            self.assertEqual(diags[1].line, 4)
            self.assertIn("res://scripts/multi_arg_missing.gd", diags[2].message)

            tscn = root / "scripts" / "demo.tscn"
            tscn_src = (
                '[ext_resource type="Script" path="res://scripts/real.gd" id="1"]\n'
                '[ext_resource type="Script" path="res://scripts/gone.gd" id="2"]\n'
            )
            tscn_diags = rule.check(tscn, tscn_src, root)
            self.assertEqual(len(tscn_diags), 1)
            self.assertIn("res://scripts/gone.gd", tscn_diags[0].message)

    def test_runner_rule_filter_rejects_unknown_rule(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            code = runner.main(["--root", tmp, "--rule", "does-not-exist", "--quiet"])
            self.assertEqual(code, 2)

    def test_runner_reports_global_errors_when_no_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            code = runner.main(["--root", tmp, "--all", "--quiet"])
            self.assertEqual(code, 1)


if __name__ == "__main__":
    unittest.main()
