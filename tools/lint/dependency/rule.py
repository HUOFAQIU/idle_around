"""将每个违规目标的全部引用合并为一条定位到首次出现处的诊断。"""

from collections import defaultdict
from pathlib import Path

from context import FileContext
from diagnostics import Diagnostic
from rules.base import Rule

from .graph import Graph
from .index import ProjectIndex
from .layers import CONFIG_PATH, Layers
from .scanner import Reference, Scanner


def _suggestion(kind: str) -> str:
    if kind == "autoload":
        return "由调用方传入所需状态或回调"
    if kind == "class_name":
        return "改用允许层中的类型或由调用方传入数据"
    if kind == "extends":
        return "将共同基类放在双方都可读取的层"
    return "由允许读取该资源的调用方加载并传入"


class DependencyBoundaryRule(Rule):
    id = "dependency-boundary"
    description = "检查跨层许可和静态加载循环，提示文件引用与模块循环"
    extensions = frozenset({".gd", ".tscn", ".tres"})

    def __init__(
        self, root: Path, config_path: Path = CONFIG_PATH, *, index: ProjectIndex | None = None
    ) -> None:
        self.graph = Graph()
        self.index = index or ProjectIndex(root)
        self.layers = Layers(config_path)
        self.scanner = Scanner(self.index)
        self._pending = [
            Diagnostic(config_path, 1, 1, self.id, error) for error in self.layers.errors
        ] + [
            Diagnostic(path, 1, 1, self.id, error) for path, error in self.index.errors
        ]

    def check_global(self) -> list[Diagnostic]:
        findings, self._pending = self._pending, []
        return findings

    def check_context(self, ctx: FileContext) -> list[Diagnostic]:
        findings = self.check_global()
        if ctx.relative is None:
            return findings
        refs = list(self.scanner.scan(ctx))
        self.graph.add(refs)
        source = self.layers.owner(ctx.relative)
        if source is None:
            findings.append(Diagnostic(
                ctx.path, 1, 1, self.id,
                f"文件不属于任何层：{ctx.relative}，请在 tools/lint/boundaries.toml 补前缀",
            ))
            return findings

        groups: dict[str, list[Reference]] = defaultdict(list)
        for ref in refs:
            groups[ref.target].append(ref)
        for target, refs in sorted(groups.items()):
            if self.layers.allowed(source, target):
                continue
            owner = self.layers.owner(target)
            assert owner is not None
            first = min(refs, key=lambda ref: (ref.line, ref.column))
            allowed = "、".join(("同层", *source.reads))
            findings.append(Diagnostic(
                ctx.path, first.line, first.column, self.id,
                f"{source.name} 层不能读 {owner.name} 层：{first.source} → {target}"
                f"（{len(refs)} 处引用，首次 {first.kind} {first.spelling}）。"
                f"允许读取 {allowed}。建议{_suggestion(first.kind)}。",
            ))
        return findings

    def cycle_diagnostics(
        self, selected: set[str] | None = None, *, show_members: bool = False
    ) -> list[Diagnostic]:
        findings = []
        for cycle in self.graph.cycles(self.layers, selected):
            ref = cycle.first
            path = " → ".join(cycle.path)
            extra = ""
            if len(cycle.members) > len(cycle.path) - 1:
                extra = f"（所在强连通分量共 {len(cycle.members)} 个成员）"
                if show_members:
                    extra += "\n  成员：" + "、".join(cycle.members)
            findings.append(Diagnostic(
                self.index.root / ref.source, ref.line, ref.column, self.id,
                f"{cycle.severity.upper()} {cycle.label}：{path}，"
                f"首条引用 {ref.kind} {ref.source} → {ref.target}{extra}",
                cycle.severity,
            ))
        return findings
