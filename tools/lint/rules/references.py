"""资源路径死链检查规则。"""

import re

from context import FileContext
from diagnostics import Diagnostic

from .base import Rule

GD_LOAD = re.compile(
    r"""\b(?:preload|load)\(\s*["']res://([^"'%{}]+)["']\s*(?:,|\))""",
    re.MULTILINE,
)
EXT_RESOURCE = re.compile(
    r"""\[ext_resource\b[^\]]*\bpath="res://([^"]+)"(?:\s|\])"""
)
EXTERNAL_MOUNT_PREFIXES = ("mods/",)


class BrokenResPathRule(Rule):
    id = "broken-res-path"
    description = "preload/load 与 ext_resource 引用的 res:// 路径必须存在"
    severity = "error"
    extensions = frozenset({".gd", ".tscn", ".tres"})

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        findings: list[Diagnostic] = []
        if ctx.suffix == ".gd":
            code_text = "\n".join(line for _, line in ctx.code_lines)
            for match in GD_LOAD.finditer(code_text):
                rel = match.group(1)
                if not self._is_missing(ctx, rel):
                    continue
                line_number = code_text.count("\n", 0, match.start()) + 1
                last_nl = code_text.rfind("\n", 0, match.start())
                column = match.start() - last_nl
                findings.append(
                    Diagnostic(
                        ctx.path,
                        line_number,
                        column,
                        self.id,
                        f"引用的资源不存在：res://{rel}",
                        self.severity,
                    )
                )
            return findings

        for line_number, line in enumerate(ctx.lines, 1):
            for match in EXT_RESOURCE.finditer(line):
                rel = match.group(1)
                if self._is_missing(ctx, rel):
                    findings.append(
                        Diagnostic(
                            ctx.path,
                            line_number,
                            match.start() + 1,
                            self.id,
                            f"ext_resource 路径不存在：res://{rel}",
                            self.severity,
                        )
                    )
        return findings

    @staticmethod
    def _is_missing(ctx: FileContext, rel: str) -> bool:
        if rel.startswith(EXTERNAL_MOUNT_PREFIXES):
            return False
        return not (ctx.root / rel).exists()
