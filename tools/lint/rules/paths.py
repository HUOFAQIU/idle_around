"""路径与文件读写边界规则。"""

import re
from pathlib import Path

from config import DEFAULT_FILE_ACCESS_ALLOWED, LintConfig
from context import FileContext
from diagnostics import Diagnostic

from .base import Rule

FILE_ACCESS = re.compile(r"\b(FileAccess|DirAccess)\b")
FILE_ACCESS_ALLOWED = DEFAULT_FILE_ACCESS_ALLOWED


class FileAccessBoundaryRule(Rule):
    id = "file-access-boundary"
    description = "文件读写集中在存档/mod/调试/打包层"
    severity = "error"
    extensions = frozenset({".gd"})

    def __init__(
        self, root: Path, config: LintConfig | None = None
    ) -> None:
        self.root = root
        self._allowed_prefixes = (
            config.file_access_allowed
            if config is not None
            else FILE_ACCESS_ALLOWED
        )

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        if ctx.relative is not None and ctx.relative.startswith(
            self._allowed_prefixes
        ):
            return []

        findings: list[Diagnostic] = []
        for line_number, line in ctx.code_lines:
            if FILE_ACCESS.search(line):
                findings.append(
                    Diagnostic(
                        ctx.path,
                        line_number,
                        1,
                        self.id,
                        "文件读写集中在存档/mod/调试/打包层；其他层走现有接口",
                        self.severity,
                    )
                )
        return findings


class ModPathRule(Rule):
    id = "mod-path-root"
    description = "mod 根路径只从 ModPaths 取"
    severity = "error"
    extensions = frozenset({".gd"})

    ALLOWED_FILE = "scripts/mod/mod_paths.gd"
    ROOT_LITERAL = re.compile(
        r"""["'](?:res://base_mods|user://mods|res://mods|user://mods\.cfg)["']"""
    )
    ROOT_FORMAT = re.compile(
        r"""["'](?:res://base_mods|user://mods|res://mods)/%(?:s|d)[^"']*["']"""
    )
    ROOT_DIR = re.compile(
        r"""["'](?:res://base_mods|user://mods|res://mods)/["']"""
    )

    def __init__(self, config: LintConfig | None = None) -> None:
        self._allowed_files = (
            config.mod_path_allowed_files
            if config is not None
            else frozenset({self.ALLOWED_FILE})
        )
        self._allowed_prefixes = (
            config.mod_path_allowed_prefixes
            if config is not None
            else ("engine_tools/modkit/",)
        )

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        if ctx.relative is not None and (
            ctx.relative in self._allowed_files
            or ctx.relative.startswith(self._allowed_prefixes)
        ):
            return []

        findings: list[Diagnostic] = []
        for line_number, line in ctx.code_lines:
            if (
                self.ROOT_LITERAL.search(line)
                or self.ROOT_FORMAT.search(line)
                or self.ROOT_DIR.search(line)
            ):
                findings.append(
                    Diagnostic(
                        ctx.path,
                        line_number,
                        1,
                        self.id,
                        "mod 根路径只从 ModPaths 取；不要裸写 res://base_mods / user://mods",
                        self.severity,
                    )
                )
        return findings
