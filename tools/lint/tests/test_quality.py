import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from config import LintConfig, QualityLimits
from duplicates import duplicate_ranges
from rules.quality import QualityRule


class QualityTest(unittest.TestCase):
    def check(self, source, path="game/example.gd", **limits):
        rule = QualityRule(LintConfig(quality=QualityLimits(**limits)))
        root = Path.cwd()
        return rule.check(root / path, source, root)

    def ids(self, *args, **kwargs):
        return [d.rule_id for d in self.check(*args, **kwargs)]

    def test_names(self):
        source = ("class_name Bad_Name\nclass inner:\n\tpass\n"
                  "const bad = 2\nenum bad { one, TWO }\n"
                  "signal badSignal\nvar badVar := 1\nfunc Bad() -> void: pass\n")
        self.assertCountEqual(self.ids(source, "Bad.gd"),
                              ["file-name"] + ["declaration-name"] * 8)

    def test_masking_and_alias(self):
        source = ('const DataSource := preload("res://game/source.gd")\n'
                  'var note := """\n  var BadName  \n"""\n'
                  '# var BadName\n@export var level: int = 1\n')
        self.assertEqual(self.ids(source), [])
        self.assertEqual(self.ids("var Bad\n", "godot_gas/gameplay_tags.gd"), [])

    def test_parameters_and_signal(self):
        source = ("signal changed(value)\nfunc run(\n\titem: Dictionary[String, int],\n"
                  "\tpos: Vector2 = Vector2(0, 0),\n\tflag := false,\n):\n\tpass\n")
        self.assertCountEqual(self.ids(source, max_parameters=3),
                              ["typed-parameter"] * 2 + ["typed-return"])

    def test_lambda(self):
        self.assertCountEqual(self.ids("var f := func(x): return x\n"),
                              ["typed-parameter", "typed-return"])

    def test_variable_scopes(self):
        source = "class Inner:\n\tvar data\n\tfunc f() -> Array:\n\t\tvar x = []\n\t\treturn x\n"
        self.assertEqual([(d.rule_id, d.severity) for d in self.check(source)],
                         [("typed-member", "error"), ("typed-array", "warning"),
                          ("typed-local", "error")])

    def test_metrics(self):
        source = ("func f(x: int, y: int) -> void:\n\tif x and y:\n\t\tpass\n"
                  "\telif x:\n\t\twhile y:\n\t\t\tbreak\n\nfunc g() -> void: pass\n")
        result = self.check(source, max_function_lines=4, max_file_lines=7,
                            max_parameters=1, max_cyclomatic_complexity=4, max_nesting=1)
        self.assertCountEqual([d.rule_id for d in result],
                              ["complexity", "file-lines", "function-lines", "parameters", "nesting"])
        self.assertTrue(all(d.severity == "warning" for d in result))

    def test_formats(self):
        source = "func f() -> void:\n    pass \n\n\n\nvar x := 123456789123"
        self.assertCountEqual(self.ids(source, max_line_length=18),
                              ["line-length", "indentation", "trailing-space", "blank-lines", "final-newline"])

    def test_long_string(self):
        self.assertEqual(self.ids('var x := "' + "x"*150 + '"\n'), [])

    def test_invalid_threshold(self):
        with self.assertRaises(ValueError):
            QualityLimits(duplicate_lines=0)

    def test_maximal_duplicate(self):
        lines = [(1, "a"), (3, "b"), (4, "c")]
        self.assertEqual(list(duplicate_ranges({"x": lines, "y": lines}, 2)),
                         [(3, "x", 1, 4, "y", 1, 4)])
        self.assertEqual(list(duplicate_ranges({"x": lines + lines}, 3)),
                         [(3, "x", 1, 4, "x", 1, 4)])
