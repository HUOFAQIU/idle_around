"""项目级索引，资源校验和依赖扫描共享同一份 UID 表。"""

import posixpath
import re
from functools import cached_property
from pathlib import Path

from lexer import masked_code_lines

EXT_RESOURCE = re.compile(r"\[ext_resource\b[^\]]*\]")
RESOURCE_PATH = re.compile(r'\bpath="([^"]+)"')
UID = re.compile(r'\buid="(uid://[a-z0-9]+)"')
CLASS_DECLARATION = re.compile(r"^\s*class_name\s+(\w+)", re.MULTILINE)


def _read_uid(path: Path) -> str:
    if path.suffix in {".res", ".scn"}:
        # Godot 4 非压缩 RSRC：固定头、类型字符串、元数据偏移、标志、UID。
        with path.open("rb") as stream:
            header = stream.read(28)
            if len(header) != 28 or header[:4] != b"RSRC":
                return ""
            order = "big" if any(header[4:8]) else "little"
            if int.from_bytes(header[12:16], order) != 4:
                return ""
            stream.seek(28 + int.from_bytes(header[24:28], order) + 8)
            flags = int.from_bytes(stream.read(4), order)
            raw = stream.read(8)
        if not flags & 2 or len(raw) != 8:
            return ""
        value = int.from_bytes(raw, order, signed=True)
        alphabet = "abcdefghijklmnopqrstuvwxy012345678"
        digits = ""
        while value > 0:
            value, remainder = divmod(value, len(alphabet))
            digits = alphabet[remainder] + digits
        return "uid://" + digits if digits else ""

    with path.open(encoding="utf-8-sig") as stream:
        if path.suffix == ".uid":
            return stream.readline().strip()
        if path.suffix == ".import":
            header = stream.read(4096).split("[deps]", 1)[0]
        else:
            header = stream.readline()
        match = UID.search(header)
        return match[1] if match else ""


class ProjectIndex:
    def __init__(self, root: Path) -> None:
        self.root = root
        self.errors: list[tuple[Path, str]] = []

    @cached_property
    def uids(self) -> dict[str, list[str]]:
        index: dict[str, list[str]] = {}
        for path in self.root.rglob("*"):
            if path.suffix not in {".uid", ".import", ".tscn", ".tres", ".res", ".scn"}:
                continue
            if any(part.startswith(".") for part in path.relative_to(self.root).parts):
                continue
            target = path.with_suffix("") if path.suffix in {".uid", ".import"} else path
            try:
                uid = _read_uid(path)
            except (OSError, UnicodeError):
                continue
            if target.is_file() and re.fullmatch(r"uid://[a-z0-9]+", uid):
                index.setdefault(uid, []).append(target.relative_to(self.root).as_posix())
        return index

    def resolve(self, source: str, ref: str) -> str | None:
        if ref.startswith("uid://"):
            targets = self.uids.get(ref, [])
            return targets[0] if len(targets) == 1 else None
        if ref.startswith("res://"):
            path = ref[6:]
        elif ":" not in ref:
            path = posixpath.join(posixpath.dirname(source), ref)
        else:
            return None
        target = posixpath.normpath(path)
        if target in (".", "..") or target.startswith(("../", "/")):
            return None
        return target + ("/" if path.endswith("/") else "")

    @cached_property
    def autoloads(self) -> dict[str, str]:
        path = self.root / "project.godot"
        declared = {}
        in_section = found = False
        try:
            lines = path.read_text(encoding="utf-8-sig").splitlines()
        except (OSError, UnicodeError):
            lines = []
        for line in lines:
            line = line.strip()
            if line.startswith("["):
                in_section = line == "[autoload]"
                found |= in_section
            elif in_section and "=" in line and not line.startswith(";"):
                name, value = line.split("=", 1)
                ref = value.strip().strip('"').lstrip("*")
                if target := self.resolve("project.godot", ref):
                    declared[name.strip()] = target
        if not found:
            self.errors.append((path, "读不到 project.godot 的 [autoload] 段，无法加载 autoload 表"))
        return declared

    @cached_property
    def classes(self) -> dict[str, str]:
        classes = {}
        for path in sorted(self.root.rglob("*.gd")):
            relative = path.relative_to(self.root)
            if any(part.startswith(".") for part in relative.parts):
                continue
            try:
                source = path.read_text(encoding="utf-8-sig")
            except (OSError, UnicodeError):
                continue
            if "class_name" not in source:
                continue
            if '"""' in source or "'''" in source:
                source = "\n".join(line for _, line in masked_code_lines(source))
            if match := CLASS_DECLARATION.search(source):
                name = match[1]
                if name in classes:
                    self.errors.append((path, f"class_name 重复定义：{name}（已在 {classes[name]} 定义）"))
                else:
                    classes[name] = relative.as_posix()
        return classes
