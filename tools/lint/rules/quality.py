"""首方脚本的声明规范、函数指标及基础格式。"""
import re
from dataclasses import dataclass, field

from config import LintConfig
from context import FileContext
from dependency.scanner import _statements
from diagnostics import Diagnostic
from .base import Rule, Subrule

SNAKE = r"_*[a-z][a-z0-9]*(?:_[a-z0-9]+)*"
PASCAL = r"[A-Z][a-zA-Z0-9]*"
UPPER = r"_*[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)*"
PATTERNS = {
    "class_name": PASCAL, "class": PASCAL, "enum": PASCAL,
    "var": SNAKE, "func": SNAKE, "signal": SNAKE, "parameter": SNAKE,
    "const": UPPER, "enum-member": UPPER,
}


def script_alias(ctx, tokens, offset):
    tail = tokens[offset:]
    eq = next((j for j, t in enumerate(tail) if t.text == "="), None)
    if eq is None:
        return False
    value = tail[eq+1:]
    if len(value) != 4 or value[0].text not in ("preload", "load"):
        return False
    literal = value[2]
    raw = ctx.lines[literal.line-1][literal.column-1:][:len(literal.text)]
    return bool(re.fullmatch(r"""["'][^"']+\.gd["']""", raw))


def class_filename(name):
    name = re.sub(r"([A-Z]+)([A-Z][a-z])", r"\1_\2", name)
    name = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", name)
    return re.sub(r"([A-Za-z])([23])_D(?=_|$)", r"\1_\2D", name).lower()


def arguments(words, start):
    """返回顶层逗号分隔的区间和右括号之后的位置。"""
    depth = 0
    parts = []
    left = start + 1
    for i in range(left, len(words)):
        word = words[i]
        if word in (")", "]", "}") and not depth:
            if left < i:
                parts.append((left, i))
            return parts, i + 1
        if word == "," and not depth:
            if left < i:
                parts.append((left, i))
            left = i + 1
        elif word in ("(", "[", "{"):
            depth += 1
        elif word in (")", "]", "}"):
            depth -= 1
    return [], len(words)


@dataclass
class Function:
    indent: int
    line: int
    name: str
    body: set = field(default_factory=set)
    blocks: list = field(default_factory=list)
    depth: int = 0
    complexity: int = 1

    def count(self, indent, tokens, words):
        self.body.update(token.line for token in tokens)
        while self.blocks and self.blocks[-1][0] >= indent:
            self.blocks.pop()
        if not words:
            return
        self.complexity += sum(w in {"if", "elif", "while", "for", "and", "or"} for w in words)
        self.complexity += sum(a == b and a in "&|" for a, b in zip(words, words[1:]))
        if self.blocks and self.blocks[-1][1] == "match" and ":" in words:
            self.blocks.append((indent, "case"))
            self.complexity += words[0] != "_"
        elif words[0] in {"if", "elif", "else", "while", "for", "match"}:
            self.blocks.append((indent, words[0]))
        self.depth = max(self.depth, sum(kind != "case" for _, kind in self.blocks))


class QualityRule(Rule):
    id = "quality"
    description = "GDScript 命名、类型、复杂度和格式"
    extensions = frozenset({".gd"})
    subrules = {
        "file-name": Subrule("脚本文件名使用 snake_case"),
        "class-file-name": Subrule("文件名应与全局类名对应"),
        "script-alias": Subrule("加载脚本类的别名使用 PascalCase"),
        "declaration-name": Subrule("类和枚举用 PascalCase，常量和枚举成员用大写下划线，其余用 snake_case"),
        "typed-parameter": Subrule("函数和信号参数声明类型"),
        "typed-return": Subrule("函数声明返回类型"),
        "typed-member": Subrule("成员变量声明类型或使用 :="),
        "typed-local": Subrule("局部变量声明类型或使用 :="),
        "typed-array": Subrule("建议声明 Array 元素类型", "warning"),
        "function-lines": Subrule("函数体有效行数", "warning"),
        "file-lines": Subrule("脚本总行数", "warning"),
        "nesting": Subrule("控制流嵌套层数", "warning"),
        "parameters": Subrule("函数参数数量", "warning"),
        "complexity": Subrule("函数圈复杂度估算", "warning"),
        "line-length": Subrule("单行字符数", "warning"),
        "blank-lines": Subrule("连续空行"),
        "indentation": Subrule("代码块使用 Tab 缩进"),
        "trailing-space": Subrule("行尾无多余空白"),
        "final-newline": Subrule("文件末尾应恰好一个换行"),
        "utf8-bom": Subrule("使用不带 BOM 的 UTF-8"),
        "line-ending": Subrule("使用 LF 换行"),
    }

    def __init__(self, config: LintConfig):
        self.config = config

    def check_context(self, ctx):
        if ctx.relative in self.config.generated_files:
            return []
        limits = self.config.quality
        findings = []

        def report(key, line, detail=""):
            rule = self.subrules[key]
            message = rule.description + (f"：{detail}" if detail else "")
            findings.append(Diagnostic(ctx.path, line, 1, key, message, rule.severity))

        def measure(key, line, value, limit, name=""):
            if value > limit:
                report(key, line, f"{name} {value} > {limit}".strip())

        def finish(fn):
            measure("function-lines", fn.line, len(fn.body), limits.max_function_lines, fn.name)
            measure("nesting", fn.line, fn.depth, limits.max_nesting, fn.name)
            measure("complexity", fn.line, fn.complexity, limits.max_cyclomatic_complexity, fn.name)

        if not re.fullmatch(SNAKE, ctx.path.stem):
            report("file-name", 1, ctx.path.name)
        measure("file-lines", 1, len(ctx.lines), limits.max_file_lines)
        self._format(ctx, report, measure)
        fn = None
        for indent, tokens in _statements(ctx):
            if not tokens:
                continue
            words = [t.text for t in tokens]
            if fn and indent <= fn.indent:
                finish(fn)
                fn = None
            if fn:
                fn.count(indent, tokens, words)

            def name(kind, i):
                token = tokens[i]
                if token.text != "_" and not re.fullmatch(PATTERNS[kind], token.text):
                    report("declaration-name", token.line, f"{kind} {token.text}")

            for i, word in enumerate(words):
                if word == "Array" and i and words[i-1] in (":", "->") and words[i+1:i+2] != ["["]:
                    report("typed-array", tokens[i].line)
                if word not in PATTERNS or i + 1 >= len(words):
                    continue
                if word == "enum" and "{" in words:
                    for start, _ in arguments(words, words.index("{"))[0]:
                        name("enum-member", start)
                anonymous = word == "func" and words[i+1] == "("
                if not anonymous and not words[i+1].isidentifier():
                    continue
                ident = tokens[i if anonymous else i+1]
                offset = i + (1 if anonymous else 2)
                tail = words[offset:]
                if word == "class_name" and re.fullmatch(PASCAL, ident.text):
                    expected = class_filename(ident.text)
                    if ctx.path.stem != expected:
                        report("class-file-name", ident.line, expected + ".gd")
                if word in ("var", "const") and script_alias(ctx, tokens, offset):
                    if not re.fullmatch(PASCAL, ident.text) or ident.text.isupper():
                        report("script-alias", ident.line, ident.text)
                elif not anonymous:
                    name(word, i+1)
                if word == "var" and (tail[:1] != [":"] or len(tail) == 1):
                    report("typed-local" if fn else "typed-member", ident.line, ident.text)
                if word not in ("signal", "func") or tail[:1] != ["("]:
                    continue
                parts, end = arguments(words, offset)
                for start, stop in parts:
                    name("parameter", start)
                    if stop-start < 3 or words[start+1] != ":" or words[start+2] == "=":
                        report("typed-parameter", tokens[start].line, words[start])
                if word == "func":
                    if words[end:end+1] != ["->"]:
                        report("typed-return", ident.line, ident.text)
                    measure("parameters", ident.line, len(parts), limits.max_parameters, ident.text)
                    if anonymous:
                        continue
                    fn = Function(indent, ident.line, ident.text)
                    if ":" in words[end:]:
                        body = words.index(":", end) + 1
                        fn.count(indent+1, tokens[body:], words[body:])
        if fn:
            finish(fn)
        return findings

    def _format(self, ctx, report, measure):
        limits = self.config.quality
        if ctx.has_bom:
            report("utf8-bom", 1)
        if ctx.has_cr:
            report("line-ending", 1)
        if not ctx.source.endswith("\n") or ctx.source.endswith("\n\n"):
            report("final-newline", len(ctx.lines))
        blanks = 0
        inside = False
        for n, masked in ctx.masked_code_lines:
            raw = ctx.lines[n-1]
            continued = inside
            if (masked.count('"""') + masked.count("'''")) % 2:
                inside = not inside
            if inside or continued:
                blanks = 0
                continue
            blanks = 0 if raw.strip() else blanks + 1
            if blanks == limits.max_consecutive_blank_lines + 1:
                report("blank-lines", n)
            if raw.rstrip(" \t") != raw:
                report("trailing-space", n)
            if raw.strip() and " " in raw[:len(raw)-len(raw.lstrip())]:
                report("indentation", n)
            shorter = re.sub(r'" *"|\' *\'', '""', masked)
            if len(shorter) > limits.max_line_length or shorter == masked:
                measure("line-length", n, len(raw), limits.max_line_length)
