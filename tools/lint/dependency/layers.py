"""按最长前缀归层，跨层许可仍按目标目录或精确文件判定。"""

import tomllib
from dataclasses import dataclass
from pathlib import Path

CONFIG_PATH = Path(__file__).resolve().parents[1] / "boundaries.toml"


@dataclass(frozen=True)
class Layer:
    name: str
    paths: tuple[str, ...]
    reads: tuple[str, ...]


def _matches(prefix: str, relative: str) -> bool:
    if prefix.endswith("/"):
        return relative.startswith(prefix)
    return relative == prefix


class Layers:
    def __init__(self, path: Path = CONFIG_PATH) -> None:
        self.layers: list[Layer] = []
        self.errors: list[str] = []
        try:
            data = tomllib.loads(path.read_text(encoding="utf-8"))
        except (OSError, UnicodeError, tomllib.TOMLDecodeError) as error:
            self.errors.append(f"层表读不出：{error}")
            return
        for item in data.get("layer", []):
            name = str(item.get("name", "")).strip()
            paths = tuple(item.get("paths", []))
            if not name or not paths:
                self.errors.append(f"层缺 name 或 paths：{item}")
                continue
            self.layers.append(Layer(name, paths, tuple(item.get("reads", []))))
        if "autoload" in data:
            self.errors.append("请删除层表中的 [autoload]，已直接从 project.godot 读取")

    def owner(self, relative: str) -> Layer | None:
        candidates = (
            (len(prefix), layer)
            for layer in self.layers
            for prefix in layer.paths
            if _matches(prefix, relative)
        )
        return max(candidates, key=lambda pair: pair[0], default=(0, None))[1]

    def allowed(self, source: Layer, target: str) -> bool:
        owner = self.owner(target)
        return (
            owner is None or owner == source or "*" in source.reads
            or any(_matches(prefix, target) for prefix in source.reads)
        )
