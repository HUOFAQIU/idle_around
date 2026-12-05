"""注释策略规则。"""

from comment_policy import MAX_CONTRACT_LEN, allowed_comment_lines, is_generated
from config import LintConfig
from context import FileContext
from diagnostics import Diagnostic

from .base import Rule


class NoCommentsRule(Rule):
    id = "no-comments"
    description = "首方代码不写普通注释，长篇 why 放 docs/"
    severity = "error"
    extensions = frozenset({".gd"})

    def __init__(self, config: LintConfig | None = None) -> None:
        self._config = config

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        generated = (
            self._config.generated_files if self._config is not None else None
        )
        if ctx.relative is not None and is_generated(ctx.relative, generated):
            return []

        limit = (
            self._config.max_contract_len
            if self._config is not None
            else MAX_CONTRACT_LEN
        )
        allowed = allowed_comment_lines(
            ctx.source, limit, comments=ctx.comments
        )
        findings: list[Diagnostic] = []
        for comment in ctx.comments:
            if comment.line in allowed:
                continue
            findings.append(
                Diagnostic(
                    ctx.path,
                    comment.line,
                    comment.column,
                    self.id,
                    "首方代码不写普通注释；长篇 why、边界、坑写进 docs/。"
                    f"仅 @export 的 Inspector 文档、@meta_* 来源标注、单行 # why:/# invariant:（≤{limit} 字）和生成文件例外",
                    self.severity,
                )
            )
        return findings
