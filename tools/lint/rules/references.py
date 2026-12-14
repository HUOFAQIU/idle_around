"""检查静态资源引用、UID 和内置 Mod 清单。"""

import json
import posixpath
import re
from pathlib import Path

from context import FileContext
from diagnostics import Diagnostic
from dependency.index import EXT_RESOURCE, RESOURCE_PATH, ProjectIndex

from .base import Rule

GD_LOAD = re.compile(
    r"""\b(?:preload|load)\(\s*["']((?:res|uid)://[^"'%{}]+)["']\s*(?:,|\))"""
)
CONTENT_KEYS = ("souls", "monsters", "vessels", "weathers", "cues", "maps", "items", "stones")


class BrokenResPathRule(Rule):
    id = "broken-res-path"
    description = "检查静态资源路径、大小写、UID 和内置 Mod 清单"
    severity = "error"
    extensions = frozenset({".gd", ".tscn", ".tres"})

    def __init__(self, root: Path, index: ProjectIndex | None = None) -> None:
        self.index = index or ProjectIndex(root)
        self.root = root
        self._names: dict[Path, set[str]] = {}

    def _problem(self, ref: str, uid: str = "") -> str:
        if ref.startswith("res://mods/"):
            return ""
        if ref.startswith("uid://"):
            uid = ref
        else:
            rel = posixpath.normpath(ref.removeprefix("res://"))
            current = self.root
            for part in rel.split("/"):
                if part in ("", ".", "..") or ":" in part or "\\" in part:
                    return f"资源路径无效：{ref}"
                if current not in self._names:
                    self._names[current] = {p.name for p in current.iterdir()} if current.is_dir() else set()
                names = self._names[current]
                if part not in names:
                    actual = next((n for n in names if n.casefold() == part.casefold()), None)
                    if actual:
                        return f"资源路径大小写不一致：{ref}，{part} 应为 {actual}"
                    return f"引用的资源不存在：{ref}"
                current /= part
            if not current.is_file():
                return f"引用的资源不是文件：{ref}"
        if uid:
            targets = self.index.uids.get(uid, [])
            if not targets:
                return f"找不到资源 UID：{uid}（{ref}）"
            if len(targets) > 1:
                return f"资源 UID 重复：{uid} 对应 {', '.join(sorted(targets))}"
            if ref.startswith("res://") and targets[0] != rel:
                return f"资源 UID 与路径不符：{uid} 指向 {targets[0]}，引用为 {ref}"
        return ""

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        findings: list[Diagnostic] = []
        if ctx.suffix == ".gd":
            code = "\n".join(line for _, line in ctx.code_lines)
            for match in GD_LOAD.finditer(code):
                if problem := self._problem(match[1]):
                    line = code.count("\n", 0, match.start()) + 1
                    col = match.start() - code.rfind("\n", 0, match.start())
                    findings.append(Diagnostic(ctx.path, line, col, self.id, problem))
            return findings

        for number, line in enumerate(ctx.lines, 1):
            for match in EXT_RESOURCE.finditer(line):
                path = RESOURCE_PATH.search(match[0])
                if not path or not path[1].startswith(('res://', 'uid://')):
                    continue
                uid = re.search(r'\buid="([^"]*)"', match[0])
                if problem := self._problem(path[1], uid[1] if uid else ""):
                    findings.append(Diagnostic(ctx.path, number, match.start() + 1, self.id, problem))
        return findings

    def check_global(self) -> list[Diagnostic]:
        findings: list[Diagnostic] = []
        for path in (self.root / "base_mods").glob("*/mod.json"):
            try:
                data = json.loads(path.read_text(encoding="utf-8-sig"))
            except (OSError, ValueError) as error:
                findings.append(Diagnostic(path, getattr(error, "lineno", 1), 1, self.id, str(error)))
                continue
            content = data.get("content", {}) if isinstance(data, dict) else None
            if not isinstance(content, dict):
                findings.append(Diagnostic(path, 1, 1, self.id, "Mod 清单及 content 必须为对象"))
                continue
            prefix = path.parent.relative_to(self.root).as_posix() + "/"
            for key in CONTENT_KEYS:
                entries = content.get(key, [])
                if not isinstance(entries, list):
                    findings.append(Diagnostic(path, 1, 1, self.id, f"content.{key} 必须为数组"))
                    continue
                field = "scene" if key == "cues" else "path"
                for i, entry in enumerate(entries):
                    raw = entry.get(field) if isinstance(entry, dict) else None
                    if not isinstance(raw, str) or not raw:
                        problem = "缺少资源路径"
                    else:
                        rel = raw[6:] if raw.startswith("res://") else prefix + raw
                        if not posixpath.normpath(rel).startswith(prefix):
                            problem = f"资源路径越出 Mod 目录：{raw}"
                        else:
                            problem = self._problem("res://" + rel)
                    if problem:
                        label = f"content.{key}[{i}].{field}"
                        findings.append(Diagnostic(path, 1, 1, self.id, f"{label}：{problem}"))
        return findings
