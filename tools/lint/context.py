"""单文件只读上下文：一次读盘，惰性缓存词法与路径信息。"""

from functools import cached_property
from pathlib import Path

from diagnostics import Diagnostic
from lexer import Comment, _scan


class FileContext:
    def __init__(self, path: Path, source: str, root: Path) -> None:
        self.path = path
        self.has_bom = source.startswith("\ufeff")
        self.has_cr = "\r" in source
        self.source = source.removeprefix("\ufeff").replace("\r\n", "\n").replace("\r", "\n")
        self.root = root
        self.suffix = path.suffix.lower()
        try:
            self.relative: str | None = (
                path.resolve().relative_to(root.resolve()).as_posix()
            )
        except ValueError:
            self.relative = None

    @classmethod
    def from_path(
        cls, path: Path, root: Path
    ) -> tuple["FileContext | None", Diagnostic | None]:
        try:
            source = path.read_bytes().decode("utf-8")
        except (OSError, UnicodeDecodeError) as error:
            return None, Diagnostic(
                path, 1, 1, "read-error", f"读取失败：{error}"
            )
        return cls(path, source, root), None

    @cached_property
    def lines(self) -> tuple[str, ...]:
        return tuple(self.source.splitlines())

    @cached_property
    def _lexed(
        self,
    ) -> tuple[
        tuple[Comment, ...],
        tuple[tuple[int, str], ...],
        tuple[tuple[int, str], ...],
    ]:
        comments, stripped, masked = _scan(self.source)
        return tuple(comments), tuple(stripped), tuple(masked)

    @cached_property
    def comments(self) -> tuple[Comment, ...]:
        return self._lexed[0]

    @cached_property
    def code_lines(self) -> tuple[tuple[int, str], ...]:
        return self._lexed[1]

    @cached_property
    def masked_code_lines(self) -> tuple[tuple[int, str], ...]:
        return self._lexed[2]
