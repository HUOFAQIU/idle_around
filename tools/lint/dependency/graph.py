"""文件正反向依赖图。每个强连通分量给出一条真实闭环，避免枚举所有简单环。"""

from collections import defaultdict, deque
from collections.abc import Iterable, Iterator
from dataclasses import dataclass

from .layers import Layers
from .scanner import Reference

STATIC = {"preload", "extends", "ext_resource"}
Adjacency = dict[str, dict[str, Reference]]


@dataclass(frozen=True)
class Cycle:
    label: str
    severity: str
    first: Reference
    path: tuple[str, ...]
    members: tuple[str, ...]


def _components(edges: Adjacency) -> Iterator[set[str]]:
    """Kosaraju 两遍迭代 DFS，长依赖链不占用 Python 递归栈。"""
    reverse = defaultdict(set)
    for source, targets in edges.items():
        for target in targets:
            reverse[target].add(source)

    seen = set()
    order = []
    for start in sorted(edges):
        stack = [(start, False)]
        while stack:
            node, done = stack.pop()
            if done:
                order.append(node)
            elif node not in seen:
                seen.add(node)
                stack.append((node, True))
                stack.extend((child, False) for child in edges.get(node, ()))

    while order:
        start = order.pop()
        if start not in seen:
            continue
        component = set()
        pending = [start]
        while pending:
            node = pending.pop()
            if node in seen:
                seen.remove(node)
                component.add(node)
                pending.extend(reverse[node])
        if len(component) > 1 or start in edges.get(start, ()):
            yield component


def _closed_path(edges: Adjacency, component: set[str], a: str, b: str) -> tuple[str, ...]:
    # 从所选边的终点找最短回路，分量内必然可达起点。
    parents = {b: None}
    queue = deque([b])
    while a not in parents:
        node = queue.popleft()
        for child in sorted(edges[node]):
            if child in component and child not in parents:
                parents[child] = node
                queue.append(child)
    path = [a]
    while path[-1] != b:
        path.append(parents[path[-1]])
    return (a, *reversed(path))


class Graph:
    def __init__(self) -> None:
        self.forward: dict[str, list[Reference]] = defaultdict(list)
        self.reverse: dict[str, list[Reference]] = defaultdict(list)

    def add(self, references: Iterable[Reference]) -> None:
        for ref in references:
            self.forward[ref.source].append(ref)
            self.reverse[ref.target].append(ref)

    def cycles(self, layers: Layers, selected: set[str] | None = None) -> Iterator[Cycle]:
        static: Adjacency = defaultdict(dict)
        files: Adjacency = defaultdict(dict)
        modules: Adjacency = defaultdict(dict)
        for source in sorted(self.forward):
            layer = layers.owner(source)
            for ref in self.forward[source]:
                if ref.kind in STATIC:
                    static[source].setdefault(ref.target, ref)
                files[source].setdefault(ref.target, ref)
                other = layers.owner(ref.target)
                if layer and other and other != layer:
                    # 增量检查优先保留选中文件作为模块间引用的证据。
                    pair = modules[layer.name]
                    if other.name not in pair or (selected and source in selected):
                        pair[other.name] = ref

        static_groups: dict[str, set[str]] = {}
        for edges, label, severity in (
            (static, "静态加载循环", "error"),
            (files, "文件引用循环", "warning"),
            (modules, "模块循环", "warning"),
        ):
            for component in _components(edges):
                if edges is static:
                    for node in component:
                        static_groups[node] = component
                candidates = []
                for source in component:
                    for target, ref in edges[source].items():
                        if target not in component or (selected is not None and ref.source not in selected):
                            continue
                        # 已在静态环内的加载边不再生成警告。混合环优先从非静态边展示。
                        hard = edges is files and target in static.get(source, ())
                        if hard and target in static_groups.get(source, ()):
                            continue
                        candidates.append((hard, source, target))
                if candidates:
                    _, a, b = min(candidates)
                    path = _closed_path(edges, component, a, b)
                    yield Cycle(label, severity, edges[a][b], path, tuple(sorted(component)))
