import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from config import LintConfig
from context import FileContext
from rules.guide import GuideRule
from rules.quality import QualityRule, class_filename


class GuideTest(unittest.TestCase):
    def ids(self, source, filename="sample.gd", rule=GuideRule):
        root = Path.cwd()
        findings = rule(LintConfig()).check(root / filename, source, root)
        if rule is GuideRule:
            for d in findings:
                self.assertEqual(d.severity, "error" if d.rule_id == "node-type" else "warning")
        return [d.rule_id for d in findings]

    def test_bytes(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            path = root / "sample.gd"
            path.write_bytes(b"\xef\xbb\xbfextends Node\r\n\r\n")
            ctx, error = FileContext.from_path(path, root)
            self.assertIsNone(error)
            self.assertEqual(ctx.source, "extends Node\n\n")
            self.assertCountEqual([d.rule_id for d in QualityRule(LintConfig()).check_context(ctx)],
                                  ["utf8-bom", "line-ending", "final-newline"])

    def test_class_names(self):
        self.assertEqual(class_filename("YAMLParser"), "yaml_parser")
        self.assertEqual(class_filename("Battle3DBridge"), "battle_3d_bridge")
        self.assertEqual(self.ids("class_name Other\n", rule=QualityRule), ["class-file-name"])

    def test_script_aliases(self):
        source = ('const MAX_HEALTH = 5\nconst ICON := preload("res://icon.png")\n'
                  'var MyClass := load("res://my_class.gd")\n'
                  'const MyParser: GDScript = preload(\n\t\t"res://parser.gd"\n)\n')
        self.assertEqual(self.ids(source, rule=QualityRule), [])
        self.assertEqual(self.ids(source.replace("MyParser", "MY_PARSER"), rule=QualityRule),
                         ["script-alias"])

    def test_operators(self):
        self.assertEqual(self.ids('if !ready && x != y: run(1,2)\n'),
                         ["boolean-operator", "one-statement", "operator-spacing"])
        self.assertEqual(self.ids('var x: int = -1\nvar id := &"a"\nvar y: Node = $Root/Child\n'
                                  'var v := Vector2(-1, 0.2)\nvar z := 1e-5\n'), [])

    def test_strings(self):
        self.assertCountEqual(self.ids("var a := 'hello'\nvar b := .5\nvar c := 1.\n"),
                              ["double-quotes", "float-literal", "float-literal"])
        self.assertEqual(self.ids("print('\"hello\"')\nprint(\"\"\"(\n! && ; .1\n\"\"\")\npass\n"), [])

    def test_collection(self):
        self.assertEqual(self.ids("var a := [\n\t1,\n\t2,\n]\n"), [])
        self.assertEqual(self.ids("var a := [\n\t1\n]\nvar b := [1,]\n"),
                         ["collection-comma", "collection-comma"])
        self.assertEqual(self.ids("run(\n\tfirst,\n\tsecond\n)\n"), ["continuation-indent"])

    def test_statement(self):
        self.assertEqual(self.ids("for item: Item in items:\n\tpass\n"), [])
        self.assertEqual(self.ids("func play(x: int) -> void: run(x)\n"), ["one-statement"])
        self.assertEqual(self.ids("func play(x: int) -> void:\n\tpass\n"), [])

    def test_inference(self):
        self.assertEqual(self.ids('var x := $Panel.visible\nvar y := get_node("X").name\n'), [])
        self.assertEqual(self.ids('var x := get_node("X")\nvar y := values.get("key")\n'
                                  'var n := items.size()\nvar value := calculate()\n'
                                  'var z := $Root/Child as Label\nvar a := Vector3()\n'),
                         ["node-type", "inferred-type"])

    def test_order(self):
        source = ("extends Node\nclass_name Sample\n@onready var panel: Panel\n"
                  "@export var level: int\n\n\nfunc _ready() -> void:\n\tpass\n"
                  "func _init() -> void:\n\tpass\n\n\nclass Inner:\n\tpass\nvar x: int\n")
        self.assertCountEqual(self.ids(source), ["declaration-order", "member-order",
                              "lifecycle-order", "definition-spacing", "inner-class-last"])

    def test_node_name(self):
        self.assertEqual(self.ids('[node name="Camera3D"]\n[node name="some_node"]\n',
                                  "sample.tscn"), ["node-name"])
