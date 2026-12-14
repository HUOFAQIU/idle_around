"""在去注释、遮蔽字符串后的代码上识别语法位置，原行只用于取字面量。"""

import re
from collections.abc import Iterator
from dataclasses import dataclass

from context import FileContext
from .index import EXT_RESOURCE, RESOURCE_PATH, UID, ProjectIndex

TOKEN = re.compile(r"""r?(?:" *"|' *')|\w+|->|[^\s]""")
RESOURCE_STRING = re.compile(r'"((?:res|uid)://[^"]+)"|"[^"]*"|;.*')
DECLARATIONS = {"var", "const", "func", "class", "enum", "signal"}


@dataclass(frozen=True)
class Reference:
    source: str
    target: str
    kind: str
    line: int
    column: int
    spelling: str


@dataclass(frozen=True)
class Token:
    text: str
    line: int
    column: int


def _statements(ctx: FileContext) -> Iterator[tuple[int, list[Token]]]:
    tokens = []
    depth = 0
    for number, masked in ctx.masked_code_lines:
        if not tokens:
            indent = len(masked) - len(masked.lstrip())
        for match in TOKEN.finditer(masked):
            word = match[0]
            if word in ("(", "[", "{"):
                depth += 1
            elif word in (")", "]", "}"):
                depth -= 1
            if word == ";" and not depth:
                yield indent, tokens
                tokens = []
            else:
                tokens.append(Token(word, number, match.start() + 1))
        if tokens and tokens[-1].text == "\\":
            tokens.pop()
        elif tokens and not depth:
            yield indent, tokens
            tokens = []
    if tokens:
        yield indent, tokens


def _bindings(words: list[str]) -> tuple[set[int], set[int]]:
    """返回当前块的声明位置和仅在下一级块生效的参数、循环变量位置。"""
    local, nested = set(), set()
    for i, word in enumerate(words[:-1]):
        if word in DECLARATIONS and words[i + 1].isidentifier():
            local.add(i + 1)
        if word == "for":
            nested.add(i + 1)
        if word not in ("func", "signal"):
            continue
        start = i + 1 if words[i + 1] == "(" else i + 2
        depth = 0
        for j in range(start, len(words)):
            if words[j] in ("(", "[", "{"):
                depth += 1
            elif words[j] in (")", "]", "}"):
                depth -= 1
                if not depth:
                    break
            elif depth == 1 and words[j - 1] in ("(", ",") and words[j].isidentifier():
                nested.add(j)
    return local, nested


def _literal(
    ctx: FileContext, words: list[str], i: int, token: Token
) -> tuple[str, str, int] | None:
    """识别可静态确定的字符串引用，返回引用类型、原文和起始列。"""
    word = token.text
    start = token.column + int(word.startswith("r"))
    end = token.column + len(word) - 2
    ref = ctx.lines[token.line - 1][start:end]
    if not ref or any(marker in ref for marker in ("%", "{", "}")):
        return None
    if i and words[i - 1] == "extends":
        kind = "extends"
    elif i >= 2 and words[i - 1] == "(" and words[i - 2] in ("load", "preload"):
        if i + 1 >= len(words) or words[i + 1] not in (",", ")"):
            return None
        kind = words[i - 2]
        if i >= 3 and words[i - 3] == "." and (i < 4 or words[i - 4] != "ResourceLoader"):
            kind = "literal"
    else:
        kind = "literal"
    if kind == "literal" and not ref.startswith(("res://", "uid://")):
        return None
    return kind, ref, start + 1


class Scanner:
    def __init__(self, index: ProjectIndex) -> None:
        self.index = index
        self.names = {**index.autoloads, **index.classes}

    def scan(self, ctx: FileContext) -> Iterator[Reference]:
        if ctx.relative is None:
            return
        if ctx.suffix != ".gd":
            yield from self._resources(ctx, ctx.relative)
            return
        # 栈项的缩进是声明该块的语句缩进，退回这一列时解除遮蔽。
        scopes = [(-1, set())]
        for indent, tokens in _statements(ctx):
            while scopes[-1][0] >= indent:
                scopes.pop()
            words = [token.text for token in tokens]
            local, nested = _bindings(words)
            params = {words[i] for i in nested}
            # 单行函数或循环的块体与声明同处一条语句。
            inline = False
            for i, token in enumerate(tokens):
                word = token.text
                prev = words[i - 1] if i else ""
                if word.startswith(('"', "'", 'r"', "r'")):
                    if literal := _literal(ctx, words, i, token):
                        kind, ref, column = literal
                        if target := self.index.resolve(ctx.relative, ref):
                            yield Reference(ctx.relative, target, kind, token.line, column, ref)
                    continue

                if word == ":" and nested and i > max(nested) and (
                    "for" in words[:i] or ")" in words[max(nested):i]
                ):
                    inline = True
                if word not in self.names or i in local or i in nested or (inline and word in params):
                    continue
                if prev == "%" and tokens[i - 1].column + 1 == token.column:
                    continue
                if prev in (".", "$", "@", "class_name") or any(word in names for _, names in scopes):
                    continue
                target = self.names[word]
                kind = "class_name" if word in self.index.classes else "autoload"
                if prev == "extends":
                    kind = "extends"
                elif target == ctx.relative:
                    continue
                yield Reference(ctx.relative, target, kind, token.line, token.column, word)

            scopes[-1][1].update(words[i] for i in local)
            if words and words[-1] == ":":
                scopes.append((indent, params))

    def _resources(self, ctx: FileContext, source: str) -> Iterator[Reference]:
        for number, line in enumerate(ctx.lines, 1):
            if line.lstrip().startswith((";", "[gd_scene", "[gd_resource")):
                continue
            if EXT_RESOURCE.match(line.lstrip()):
                # 同一 ext_resource 的 UID 与 path 是一个依赖，冲突由资源规则报告。
                path = RESOURCE_PATH.search(line) or UID.search(line)
                if path and (target := self.index.resolve(source, path[1])):
                    yield Reference(source, target, "ext_resource", number, path.start(1) + 1, path[1])
                continue
            for match in RESOURCE_STRING.finditer(line):
                if match[1] and (target := self.index.resolve(source, match[1])):
                    yield Reference(source, target, "literal", number, match.start(1) + 1, match[1])
