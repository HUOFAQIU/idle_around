"""Godot 4.7 风格建议。仅诊断能从源码确定的写法，不重排声明。"""

import re

from diagnostics import Diagnostic
from .base import Rule, Subrule

NODE = re.compile(r'^\[node\s+name="([^"]+)"')
FLOAT = re.compile(r"(?<![\w.])\.\d|\b\d[\d_]*\.(?![\w.])")
INLINE = re.compile(r"^(?:if |elif |else:|for |while |(?:static )?func \w+)")
OPERATOR = re.compile(
    r"(?P<before>[ \t]*)(?P<op>:=|->|==|!=|>=|<=|<<=?|>>=?|[-+*/%&|^]=|\*\*|[-+*/%=<>^&|])(?P<after>[ \t]*)"
)
LIFECYCLE = ["_init", "_enter_tree", "_ready", "_process", "_physics_process"]
DECL = re.compile(r"^(class_name|extends|signal|enum|const|static var|var|static func|func|class)\b")
RANK = {"class_name": 1, "extends": 2, "signal": 3, "enum": 4, "const": 5,
        "static var": 6, "export": 7, "var": 8, "onready": 9, "static func": 11,
        "func": 18, "class": 19}
ANNOTATION = re.compile(r"^@(\w+)(?:\([^)]*\))?\s*")
INFERENCE = re.compile(r"\bvar\s+\w+\s*:=\s*(.+)")
NODE_GET = re.compile(r"^(?:\w+\.)*(?:get_node|get_node_or_null|find_child)\s*\(")
NODE_PATH = re.compile(r"""[$%](?:[\w%/]+|" *"|' *')""")


def bad_spacing(code):
    code = re.sub(r"\$[\w%/]+", "node", code)
    if re.search(r",(?=[^\s)\]}]|  |\t)|\s,", code):
        return True
    for match in OPERATOR.finditer(code):
        left, op, right = match.groups()
        prefix = code[:match.start()].rstrip()
        if not prefix or match.end() == len(code):
            continue
        if op in ("+", "-", "%", "&", "*", "^") and (
            prefix[-1] in "([{:,+-*/%=<>!&|^" or
            re.search(r"\b(?:return|if|elif|else|and|or|not|in|await|when)$", prefix) or
            re.search(r"\d[eE]$", prefix)
        ):
            continue
        if op in ("&", "^") and code[match.end()] in "\"'":
            continue
        if left != " " or right != " ":
            return True
    return False


def declaration(code, annotations):
    match = DECL.match(code)
    if not match:
        return None
    kind = match[1]
    if kind == "var":
        if "onready" in annotations:
            kind = "onready"
        elif any(a.startswith("export") for a in annotations):
            kind = "export"
    if kind in ("func", "static func"):
        method = re.match(r"(?:static )?func\s+(\w+)", code)
        if method and method[1] == "_static_init":
            return 10
        if method and method[1] in LIFECYCLE:
            return 12 + LIFECYCLE.index(method[1])
    return RANK[kind]


def check_order(ctx, report):
    previous = None
    annotations = []
    start = 0
    for n, line in ctx.masked_code_lines:
        if not line.strip() or line[0].isspace():
            continue
        code = line.strip()
        while match := ANNOTATION.match(code):
            if not annotations:
                start = n
            annotations.append(match[1])
            code = code[match.end():]
        if not code:
            continue
        first = start if annotations else n
        rank = declaration(code, annotations)
        annotations.clear()
        if rank is None:
            continue
        if previous and rank < previous:
            if previous == 19:
                report("inner-class-last", n)
            elif 12 <= rank <= 16:
                report("lifecycle-order", n)
            elif 6 <= rank <= 9 and previous <= 9:
                report("member-order", n)
            else:
                report("declaration-order", n)
        if previous and rank >= 10:
            i = first - 2
            while i >= 0 and ctx.lines[i].lstrip().startswith("#"):
                i -= 1
            if i >= 0 and (ctx.lines[i].strip() or (i and ctx.lines[i-1].strip())):
                report("definition-spacing", first)
        previous = rank


def direct_node(value):
    if NODE_PATH.fullmatch(value):
        return True
    match = NODE_GET.match(value)
    if not match:
        return False
    depth = 1
    for i in range(match.end(), len(value)):
        depth += (value[i] == "(") - (value[i] == ")")
        if depth == 0:
            return i == len(value)-1
    return False


def check_inference(code, n, report):
    match = INFERENCE.search(code)
    if not match:
        return
    value = match[1].strip()
    if re.search(r"\bas\s+\w+", value):
        return
    if direct_node(value):
        report("node-type", n)
    elif re.fullmatch(r"[+-]?\d[\d_]*(?:\.\d+)?", value):
        report("inferred-type", n)
    elif re.match(r"^(?:\w+\.)*(?:get|call|callv|get_meta|get_indexed|parse_string|str_to_var|bytes_to_var)\s*\(", value):
        report("inferred-type", n)


def inline_body(code):
    if not INLINE.match(code):
        return False
    depth = 0
    for i, char in enumerate(code):
        if char in "([{":
            depth += 1
        elif char in ")]}":
            depth -= 1
        elif char == ":" and depth == 0:
            if code.startswith("for ") and " in " not in code[:i]:
                continue
            return bool(code[i+1:].strip())
    return False


def is_collection(prefix, char):
    prefix = prefix.rstrip()
    return char == "{" or (char == "[" and (
        prefix == "return" or not re.search(r"[\w)\]]$", prefix)))


def check_lines(ctx, report):
    stack = []
    warned = set()
    inside = False
    for n, line in ctx.masked_code_lines:
        was_inside = inside
        if (line.count('"""') + line.count("'''")) % 2:
            inside = not inside
        code = line.strip()
        if not code or (was_inside and inside):
            continue
        raw = ctx.lines[n-1]
        if re.search(r"&&|\|\||!(?!=)", code):
            report("boolean-operator", n)
        if ";" in code.rstrip(";") or inline_body(code):
            report("one-statement", n)
        if FLOAT.search(code):
            report("float-literal", n)
        if bad_spacing(code):
            report("operator-spacing", n)
        if not inside and not was_inside:
            for literal in re.finditer(r"' *'", line):
                body = raw[literal.start()+1:literal.end()-1]
                if body.count('"') <= body.count("\\'"):
                    report("double-quotes", n)
                    break
        check_inference(code, n, report)
        indent = len(line) - len(line.lstrip())
        if stack and re.search(r"\bfunc\s*\(", code):
            stack[-1][4] = True
        if stack and not was_inside and not code.startswith((")", "]", "}")):
            opening, base, collection, _, is_lambda = stack[-1]
            if (not is_lambda and not re.search(r"\bfunc\s*\(", code)
                    and opening not in warned and indent != base + (1 if collection else 2)):
                warned.add(opening)
                report("continuation-indent", n)
        for i, char in enumerate(code):
            if char in "([{":
                collection = is_collection(code[:i], char)
                stack.append([n, indent, collection, "", "func(" in code or "func (" in code])
            elif char in ")]}" and stack:
                start, _, collection, last, _ = stack.pop()
                if collection and last and (start != n) != (last == ","):
                    report("collection-comma", n)
                if stack:
                    stack[-1][3] = char
            elif stack and not char.isspace():
                stack[-1][3] = char


class GuideRule(Rule):
    id = "godot-guide"
    description = "Godot 4.7 编码风格建议"
    extensions = frozenset({".gd", ".tscn"})
    subrules = {key: Subrule(message, "warning") for key, message in {
        "boolean-operator": "布尔运算优先使用 and、or、not",
        "one-statement": "每行一条语句，块体另起一行",
        "collection-comma": "多行数组、字典、枚举保留末尾逗号，单行省略",
        "float-literal": "浮点数字的小数点两侧都写数字",
        "definition-spacing": "顶层函数和内部类定义前留两个空行",
        "double-quotes": "无需额外转义时优先使用双引号",
        "declaration-order": "依次排列 class_name、extends、信号、枚举、常量、变量和方法",
        "member-order": "成员变量按 static、导出、普通、onready 排列",
        "lifecycle-order": "生命周期方法按 _init、_enter_tree、_ready、_process、_physics_process 排列并放在普通方法前",
        "inner-class-last": "内部类放在脚本末尾",
        "inferred-type": "数字字面量或动态取值建议显式声明类型",
        "node-name": "节点名建议使用 PascalCase",
        "continuation-indent": "表达式续行缩进两级，集合元素缩进一级",
        "operator-spacing": "二元运算符两侧和逗号后使用一个空格",
    }.items()}
    subrules["node-type"] = Subrule("直接获取节点时显式声明或转换类型")

    def __init__(self, config):
        self.generated = config.generated_files

    def check_context(self, ctx):
        found = []

        def report(key, n):
            rule = self.subrules[key]
            found.append(Diagnostic(ctx.path, n, 1, key, rule.description, rule.severity))

        if ctx.suffix == ".tscn":
            for n, line in enumerate(ctx.lines, 1):
                match = NODE.match(line)
                if match and not re.fullmatch(r"[A-Z][a-zA-Z0-9]*", match[1]):
                    report("node-name", n)
        elif ctx.relative not in self.generated:
            check_order(ctx, report)
            check_lines(ctx, report)
        return found
