import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from config import QualityLimits
from formatter import formatted


class FormatterTest(unittest.TestCase):
    def normalize(self, source, limit=99):
        root = Path.cwd()
        args = (root, QualityLimits(max_line_length=limit))
        path = root / "game/example.gd"
        result = formatted(path, source, *args)
        self.assertEqual(result, formatted(path, result, *args))
        return result

    def test_lambda_in_later_argument(self):
        source = ("setup(\n\t\tname,\n\tfunc(x: int) -> void:\n"
                  "\t\tif x:\n\t\t\treturn\n\t\tshow()\n)\n")
        self.assertEqual(self.normalize(source), source)

    def test_dictionary_lambda(self):
        source = ('var options := {\n\t"action": func() -> void:\n'
                  '\t\tif active:\n\t\t\trefresh()\n\t\tshow(),\n}\n')
        self.assertEqual(self.normalize(source), source)

    def test_literal_contents(self):
        source = ('var t := """a   \n\n\n\nfunc f():\n\t a; b\n"""\n'
                  'var text := "a; b, # ()"\n')
        self.assertEqual(self.normalize(source), source)

    def test_separate_statements_and_definitions(self):
        source = 'func f() -> void:\n\ta(";"); b()\nfunc g() -> void:\n\tpass\n'
        expected = 'func f() -> void:\n\ta(";")\n\tb()\n\n\nfunc g() -> void:\n\tpass\n'
        self.assertEqual(self.normalize(source), expected)

    def test_collection_and_nested_call(self):
        source = 'var a := [{\n"one": f(\n1,\n2\n)\n}]\n'
        expected = 'var a := [{\n\t"one": f(\n\t\t\t1,\n\t\t\t2\n),\n},]\n'
        self.assertEqual(self.normalize(source), expected)

    def test_wrapped_call(self):
        source = 'update(first, fn(2, 3), "four, five")\n'
        expected = 'update(\n\t\tfirst,\n\t\tfn(2, 3),\n\t\t"four, five"\n)\n'
        self.assertEqual(self.normalize(source, 25), expected)

    def test_wrapped_ternary(self):
        source = 'var value := first if condition else second\n'
        expected = 'var value := (\n\t\tfirst\n\t\tif condition\n\t\telse second\n)\n'
        self.assertEqual(self.normalize(source, 30), expected)

    def test_newline_and_bom(self):
        self.assertEqual(self.normalize("\ufeffextends Node  \r\n\r\n"), "extends Node\n")
