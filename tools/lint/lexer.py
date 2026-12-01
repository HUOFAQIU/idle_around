"""轻量 GDScript 词法扫描器：统一处理注释、单行/三引号/原始字符串。"""

from dataclasses import dataclass
from typing import Iterator


@dataclass(frozen=True)
class Comment:
    line: int
    column: int
    text: str


def _is_ident_char(char: str) -> bool:
    return char.isalnum() or char == "_"


def _scan(source: str) -> tuple[list[Comment], list[tuple[int, str]], list[tuple[int, str]]]:
    comments: list[Comment] = []
    stripped_lines: list[tuple[int, str]] = []
    masked_lines: list[tuple[int, str]] = []
    triple: str | None = None
    triple_raw = False

    for line_number, line in enumerate(source.splitlines(), 1):
        index = 0
        length = len(line)
        code_end = length
        masked_chars: list[str] = []

        while index < length:
            if triple is not None:
                if line.startswith(triple, index):
                    masked_chars.append(triple)
                    index += 3
                    triple = None
                    triple_raw = False
                elif not triple_raw and line[index] == "\\" and index + 1 < length:
                    masked_chars.append("  ")
                    index += 2
                else:
                    masked_chars.append(" ")
                    index += 1
                continue

            char = line[index]
            if char == "#":
                comments.append(Comment(line_number, index + 1, line[index:]))
                code_end = index
                break

            is_raw = (
                char == "r"
                and index + 1 < length
                and line[index + 1] in ("'", '"')
                and (index == 0 or not _is_ident_char(line[index - 1]))
            )
            if is_raw:
                masked_chars.append(char)
                index += 1
                char = line[index]

            if char in ("'", '"'):
                marker = char * 3
                if line.startswith(marker, index):
                    triple = marker
                    triple_raw = is_raw
                    masked_chars.append(marker)
                    index += 3
                    continue

                masked_chars.append(char)
                index += 1
                while index < length:
                    cur = line[index]
                    if not is_raw and cur == "\\" and index + 1 < length:
                        masked_chars.append("  ")
                        index += 2
                    elif cur == char:
                        masked_chars.append(cur)
                        index += 1
                        break
                    else:
                        masked_chars.append(" ")
                        index += 1
                continue

            masked_chars.append(char)
            index += 1

        stripped_lines.append((line_number, line[:code_end]))
        masked_lines.append((line_number, "".join(masked_chars)))

    return comments, stripped_lines, masked_lines


def iter_comments(source: str) -> Iterator[Comment]:
    """产出真正的注释；字符串里的 # 不算。"""
    comments, _, _ = _scan(source)
    return iter(comments)


def code_lines(source: str) -> list[tuple[int, str]]:
    """返回去掉行尾注释后的代码行；行号保持 1 起。"""
    _, stripped_lines, _ = _scan(source)
    return stripped_lines


def masked_code_lines(source: str) -> list[tuple[int, str]]:
    """返回去掉注释并将字符串字面量内容替换为空格后的代码行。"""
    _, _, masked_lines = _scan(source)
    return masked_lines
