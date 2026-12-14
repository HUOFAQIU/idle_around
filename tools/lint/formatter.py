"""首方 GDScript 的保守格式化。先计算完整变更，检查模式不写回。"""
import argparse
from dataclasses import dataclass
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))

from context import FileContext
from rules.guide import check_order, is_collection
from runner import _collect_all, _DEFAULT_CONFIG


@dataclass
class Block:
    line: int
    base: int
    collection: bool
    last: str = ""
    last_line: int = 0
    callback: bool = False


def wrap_expression(raw, masked):
    """用一对括号包围完整右值或条件，仅在最外层关键字前换行。"""
    head = re.match(r"^\t*(?:(?:if|elif|while|return) |[\w. :]+?= )", masked)
    if not head or masked.endswith((",", "\\")):
        return [raw]
    start = head.end()
    end = len(raw) - int(masked.endswith(":"))
    depth = 0
    cuts = [start]
    for match in re.finditer(r"[\[\](){}]|\b(?:if|else|and|or)\b", masked[start:end]):
        token = match[0]
        if token in "([{":
            depth += 1
        elif token in ")]}":
            depth -= 1
        elif not depth and match.start():
            cuts.append(start+match.start())
        if depth < 0:
            return [raw]
    if depth or len(cuts) < 2:
        return [raw]
    indent = raw[:len(raw)-len(raw.lstrip())]
    cuts.append(end)
    return ([raw[:start] + "("]
            + [indent + "\t\t" + raw[a:b].strip() for a,b in zip(cuts,cuts[1:])]
            + [indent + ")" + raw[end:]])


def wrap_call(raw, masked, limit):
    """只在完整的参数列表或集合边界拆行，不对运算表达式猜测优先级。"""
    if len(raw) <= limit or re.search(r"\bfunc\s*\(", masked) or len(raw) != len(masked):
        return [raw]
    if len(re.sub(r'" *"|\' *\'', '""', masked)) <= limit:
        return [raw]
    stack = []
    for i, char in enumerate(masked):
        if char in "([{":
            stack.append((i, []))
        elif char == "," and stack:
            stack[-1][1].append(i)
        elif char in ")]}" and stack:
            left, commas = stack.pop()
            if stack or not commas or not masked[commas[-1]+1:i].strip():
                continue
            if masked[left] == "[" and not is_collection(masked[:left], "["):
                continue
            if masked[left] == "(" and not re.search(r"\w$", masked[:left]):
                continue
            indent = raw[:len(raw)-len(raw.lstrip())]
            stops = [left] + commas + [i]
            parts = [raw[a+1:b].strip() for a, b in zip(stops, stops[1:])]
            if not all(parts):
                continue
            return [raw[:left+1]] + [indent + "\t" + part + ("," if j < len(parts)-1
                    or masked[left] != "(" else "") for j, part in enumerate(parts)] + [indent + raw[i:]]
    return wrap_expression(raw, masked)


def format_pass(ctx, limits):
    gaps = set()
    check_order(ctx, lambda key, n: gaps.add(n) if key == "definition-spacing" else None)
    lines = list(ctx.lines)
    for n in gaps:
        i = n-1
        while i and lines[i-1].lstrip().startswith("#"):
            i -= 1
        if i:
            lines[i] = "\n" * (2 if lines[i-1].strip() else 1) + lines[i]

    result = []
    blocks = []
    triple = False
    blanks = 0
    for n, masked in ctx.masked_code_lines:
        raw = lines[n-1]
        before = triple
        triple ^= bool((masked.count('"""') + masked.count("'''")) % 2)
        if before and triple:
            result.append(raw)
            continue
        if not triple:
            raw = raw.rstrip(" \t")
        if not raw:
            blanks += 1
            if blanks <= limits.max_consecutive_blank_lines:
                result.append("")
            continue
        blanks = 0
        code = masked.strip()
        starts_callback = bool(re.search(r"\bfunc\s*\(", code))
        if blocks and starts_callback:
            blocks[-1].callback = True
        callback = any(b.callback for b in blocks) or starts_callback
        protected = callback or triple or before or not code
        if blocks and not protected and not code.startswith((")", "]", "}")):
            parent = blocks[-1]
            raw = "\t" * (parent.base + (1 if parent.collection else 2)) + raw.lstrip()
        indent = len(raw) - len(raw.lstrip())
        if not protected and not blocks and ";" in code and ":" not in code and raw == lines[n-1]:
            cuts = [j for j, char in enumerate(masked) if char == ";"]
            ends = [-1] + cuts + [len(raw)]
            result.extend("\t"*indent + raw[a+1:b].strip() for a, b in zip(ends, ends[1:])
                          if raw[a+1:b].strip())
            continue

        inserts = []
        for i, char in enumerate(code):
            if char in "([{":
                blocks.append(Block(n, indent, is_collection(code[:i], char), callback=callback))
            elif char in ")]}" and blocks:
                block = blocks.pop()
                if (block.collection and block.line != n and block.last not in ("", ",")
                        and block.last_line and block.last_line < n and not protected):
                    previous = result[block.last_line-1]
                    if "#" not in previous and not previous.endswith(","):
                        result[block.last_line-1] += ","
                elif (block.collection and block.line != n and block.last_line == n
                      and block.last != "," and not protected):
                    inserts.append(indent + i)
            if blocks and not char.isspace():
                blocks[-1].last = char
                blocks[-1].last_line = len(result)+1
        for i in reversed(inserts):
            raw = raw[:i] + "," + raw[i:]
        if protected or raw != lines[n-1] or blocks or "#" in raw or "\n" in raw:
            result.append(raw)
        else:
            result.extend(wrap_call(raw, masked, limits.max_line_length))
    return "\n".join(result).rstrip("\n") + "\n"


def formatted(path, source, root, limits):
    for _ in range(10):
        updated = format_pass(FileContext(path, source, root), limits)
        if updated == source:
            return updated
        source = updated
    raise ValueError(f"格式化未收敛：{path}")


def main():
    parser = argparse.ArgumentParser()
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--format", action="store_true")
    mode.add_argument("--format-check", action="store_true")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    config = _DEFAULT_CONFIG
    changes = []
    for path in _collect_all(root, config):
        rel = path.relative_to(root).as_posix()
        if path.suffix.lower() != ".gd" or rel in config.generated_files or path.is_symlink():
            continue
        source = path.read_bytes()
        updated = formatted(path, source.decode("utf8"), root, config.quality).encode("utf8")
        if source != updated:
            changes.append((path, source, updated))
            print(rel)
    if args.format:
        for path, source, updated in changes:
            if path.read_bytes() != source:
                raise RuntimeError(f"文件已被其他进程修改：{path}")
            path.write_bytes(updated)
    print(f"{'已格式化' if args.format else '需要格式化'} {len(changes)} 个脚本")
    return int(args.format_check and bool(changes))


if __name__ == "__main__":
    raise SystemExit(main())
