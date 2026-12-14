"""Lint 规则基类。"""

from pathlib import Path
from typing import NamedTuple

from context import FileContext
from diagnostics import Diagnostic


class Subrule(NamedTuple):
    description: str
    severity: str = "error"


class Rule:
    id = ""
    description = ""
    severity = "error"
    extensions: frozenset[str] = frozenset()
    subrules: dict[str, Subrule] = {}

    def applies_to(self, path: Path) -> bool:
        return path.suffix.lower() in self.extensions

    def check(
        self, path: Path, source: str, root: Path
    ) -> list[Diagnostic]:
        return self.check_context(FileContext(path, source, root))

    def check_global(self) -> list[Diagnostic]:
        return []

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        raise NotImplementedError
