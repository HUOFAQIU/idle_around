"""资源命名规则。"""

import re

from context import FileContext
from diagnostics import Diagnostic

from .base import Rule

CJK = re.compile(r"[㐀-䶿一-鿿豈-﫿]")
RESOURCE_NAME = re.compile(r"resource_name\s*=\s*([\"'])(.*?)\1")


class ResourceNameRule(Rule):
    id = "resource-name-cjk"
    description = "资源不填中文 resource_name"
    severity = "error"
    extensions = frozenset({".gd", ".tscn", ".tres"})

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        lines = (
            ctx.code_lines
            if ctx.suffix == ".gd"
            else tuple(enumerate(ctx.lines, 1))
        )
        findings: list[Diagnostic] = []
        for line_number, line in lines:
            for match in RESOURCE_NAME.finditer(line):
                if CJK.search(match.group(2)):
                    findings.append(
                        Diagnostic(
                            ctx.path,
                            line_number,
                            match.start() + 1,
                            self.id,
                            "资源不填中文 resource_name；文件名也不带固定数值",
                            self.severity,
                        )
                    )
        return findings
