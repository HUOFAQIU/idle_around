"""依赖提取、分层和图查询的回归测试。"""

import io
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest.mock import patch
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import runner
from context import FileContext
from dependency.rule import DependencyBoundaryRule


class DependencyTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.write("project.godot", '[autoload]\nStore="*res://scripts/store.gd"\n')
        self.write("scripts/store.gd", "")
        self.write("scripts/data.gd", "class_name Data\n")
        self.write("scripts/data.gd.uid", "uid://abc\n")
        self.rule = DependencyBoundaryRule(self.root)

    def write(self, relative, text):
        path = self.root / relative
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_text(text, encoding="utf-8")
        return path

    def scan(self, text, relative="game/a.gd"):
        ctx = FileContext(self.root / relative, text, self.root)
        return list(self.rule.scanner.scan(ctx))

    def test_scoped_names_and_nested_arguments(self):
        refs = self.scan(
            "func f(\n    Store, value: Data = make(1, Data.new())\n):\n"
            "    Store.foo()\n"
            "    if value:\n"
            "        var Data = value\n"
            "        Data.foo()\n"
            "    for Data in value:\n"
            "        Data.foo()\n"
            "    return Data.new()\n"
            "func g():\n"
            "    Store.Data()\n"
        )
        self.assertEqual([(r.spelling, r.line) for r in refs],
                         [("Data", 2), ("Data", 2), ("Data", 10), ("Store", 12)])

    def test_uid_relative_and_named_references_merge(self):
        text = (
            'extends "../scripts/./data.gd"\n'
            'var x: Data\n'
            'const D = preload(\n    "uid://abc"\n)\n'
            'var y = load("../scripts/data.gd")\n'
        )
        refs = self.scan(text)
        self.assertEqual([r.kind for r in refs], ["extends", "class_name", "preload", "load"])
        self.assertEqual({r.target for r in refs}, {"scripts/data.gd"})
        self.assertEqual((refs[2].line, refs[2].column), (4, 6))
        finding, = self.rule.check(self.root / "game/a.gd", text, self.root)
        self.assertEqual((finding.line, finding.column), (1, 10))
        for part in ("domain 层不能读 script 层", "game/a.gd → scripts/data.gd", "4 处引用",
                     "允许读取", "scripts/config/game_colors.gd", "建议"):
            self.assertIn(part, finding.message)

    def test_resource_metadata_is_not_an_extra_edge(self):
        for suffix in (".tres", ".tscn"):
            refs = self.scan(
                '[gd_resource uid="uid://abc"]\n'
                '[ext_resource uid="uid://abc" path="../scripts/data.gd" id="1"]\n'
                '[ext_resource uid="uid://abc" id="2"]\n'
                '; path="res://scripts/ignored.gd"\n', "game/a" + suffix
            )
            self.assertEqual([(r.target, r.kind) for r in refs],
                             [("scripts/data.gd", "ext_resource")] * 2)

    def test_dynamic_and_unresolved_references(self):
        self.assertEqual(self.scan(
            'load("res://scripts/%s.gd" % name)\nload("res://scripts/" + name)\n'
            'load("uid://unknown")\nload("../../outside.gd")\n'
            '# preload("res://scripts/data.gd")\n'
            'var x = """\nData Store\n"""\n'
        ), [])

    def test_ambiguous_uid_is_left_to_resource_validator(self):
        self.write("scripts/store.gd.uid", "uid://abc\n")
        self.assertEqual(self.scan('load("uid://abc")'), [])

    def cli(self, *args):
        out = io.StringIO()
        with redirect_stdout(out), redirect_stderr(out):
            code = runner.main(["--root", str(self.root), *args])
        return code, out.getvalue()

    def test_queries_preserve_every_use_and_direction(self):
        self.write("game/a.gd", 'var a: Data\nvar b = load("uid://abc")\n')
        self.write("game/b.gd", "var c: Data\n")
        code, deps = self.cli("--deps", "res://game/a.gd")
        self.assertEqual(code, 0)
        self.assertIn("game/a.gd:1:8 → scripts/data.gd [class_name] Data", deps)
        self.assertIn("game/a.gd:2:15 → scripts/data.gd [load] uid://abc", deps)
        self.assertNotIn("game/b.gd", deps)
        code, reverse = self.cli("--dependents", str(self.root / "scripts/data.gd"))
        self.assertEqual(code, 0)
        self.assertEqual(reverse.count("→ scripts/data.gd"), 3)
        self.assertNotIn("scripts/data.gd:", reverse)
        self.assertEqual(self.cli("--deps", "missing.gd")[0], 2)
        self.assertEqual(self.cli("--dependents", "../outside")[0], 2)

    def test_static_cycle_found_inside_mixed_component(self):
        self.write("game/a.gd", 'class_name A\nvar x: B\nconst S = preload("a.tscn")\n')
        self.write("game/b.gd", "class_name B\nvar x: A\n")
        self.write("game/a.tscn", '[ext_resource path="res://game/a.gd"]')
        code, output = self.cli("--cycles")
        self.assertEqual(code, 1)
        self.assertEqual(output.count("ERROR 静态加载循环"), 1)
        self.assertIn("game/a.gd → game/a.tscn → game/a.gd", output)
        self.assertIn("WARNING 文件引用循环", output)
        self.assertIn("game/a.gd → game/b.gd → game/a.gd", output)

    def test_type_and_runtime_cycles_are_only_warnings(self):
        self.write("game/a.gd", 'class_name A\nvar x: B\n')
        self.write("game/b.gd", 'class_name B\nvar x: A\n')
        self.write("game/c.gd", 'const S = preload("d.gd")\n')
        self.write("game/d.gd", 'func f():\n    return load("c.gd")\n')
        code, output = self.cli("--cycles")
        self.assertEqual(code, 0)
        self.assertEqual(output.count("WARNING 文件引用循环"), 2)
        self.assertNotIn("静态加载", output)
        self.assertEqual(self.cli("--cycles", "--strict")[0], 1)

    def test_module_cycle_without_file_cycle(self):
        self.write("game/a.gd", 'const X = preload("../scripts/config/game_colors.gd")')
        self.write("scripts/config/game_colors.gd", "")
        self.write("scripts/b.gd", 'const X = preload("../game/a.gd")')
        code, output = self.cli("--rule", "dependency-boundary")
        self.assertEqual(code, 0)
        self.assertIn("WARNING 模块循环", output)
        self.assertNotIn("文件引用循环", output)
        self.assertNotIn("静态加载循环", output)

    def test_incremental_includes_unchanged_edges_but_not_unrelated_cycles(self):
        a = self.write("game/a.gd", 'extends "b.gd"\n')
        self.write("game/b.gd", 'extends "a.gd"\n')
        self.write("game/c.gd", 'const S = preload("c.gd")\n')
        flags = ("--rule", "dependency-boundary")
        with patch.object(runner, "_collect_staged", return_value=[a]):
            for args in (("--file", "game/a.gd"), ("--staged",)):
                code, output = self.cli(*flags, *args)
                self.assertEqual(code, 1)
                self.assertIn("game/a.gd → game/b.gd → game/a.gd", output)
                self.assertNotIn("game/c.gd", output)
        self.assertEqual(self.cli(*flags, "--file", "scripts/data.gd")[0], 0)
        code, output = self.cli(*flags, "--all")
        self.assertEqual(code, 1)
        self.assertEqual(output.count("ERROR 静态加载循环"), 2)
        self.assertIn("game/c.gd → game/c.gd", output)
        self.assertNotIn("WARNING", output)

    def test_inline_shadow_node_paths_and_global_base_type(self):
        refs = self.scan(
            "extends Data\nfunc f(Store): return Store.foo()\n"
            "func g():\n    %Store.show()\n    $Data.show()\n"
            "    var t: Data = Store.make()\n"
        )
        self.assertEqual([(r.kind, r.line) for r in refs],
                         [("extends", 1), ("class_name", 6), ("autoload", 6)])

    def test_relative_raw_string_and_resource_loader(self):
        refs = self.scan(
            'ResourceLoader.load(r"../scripts/data.gd", "Script")\n'
            'var x = cache.load("data.gd")\n'
            'var y = preload(\'../scripts/data.gd\')\n'
        )
        self.assertEqual([(r.kind, r.column) for r in refs], [("load", 23), ("preload", 18)])

    def test_incremental_does_not_label_static_subcycle_as_warning(self):
        self.write("game/a.gd", 'class_name A\nextends "b.gd"\nvar other: C\n')
        self.write("game/b.gd", 'extends "a.gd"\n')
        self.write("game/c.gd", 'class_name C\nvar other: A\n')
        code, output = self.cli("--rule", "dependency-boundary", "--file", "game/b.gd")
        self.assertEqual(code, 1)
        self.assertIn("ERROR 静态加载循环", output)
        self.assertNotIn("WARNING", output)
