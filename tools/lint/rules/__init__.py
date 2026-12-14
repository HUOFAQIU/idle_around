"""项目 lint 规则注册表与向后兼容重导出。"""

from pathlib import Path

from config import LintConfig, load_config

from .base import Rule
from .comments import NoCommentsRule
from .invariants import ProjectInvariantsRule
from .paths import FILE_ACCESS_ALLOWED, FileAccessBoundaryRule, ModPathRule
from .references import BrokenResPathRule
from .style import ResourceNameRule
from .quality import QualityRule
from .guide import GuideRule


def build_rules(
    root: Path, config: LintConfig | None = None
) -> list[Rule]:
    from dependency.index import ProjectIndex
    from dependency.rule import DependencyBoundaryRule

    index = ProjectIndex(root)
    resolved = config if config is not None else load_config()
    return [
        NoCommentsRule(resolved),
        QualityRule(resolved),
        GuideRule(resolved),
        ResourceNameRule(),
        FileAccessBoundaryRule(resolved),
        ModPathRule(resolved),
        BrokenResPathRule(root, index),
        DependencyBoundaryRule(root, index=index),
        ProjectInvariantsRule(root),
    ]


__all__ = [
    "BrokenResPathRule",
    "FILE_ACCESS_ALLOWED",
    "FileAccessBoundaryRule",
    "ModPathRule",
    "NoCommentsRule",
    "ProjectInvariantsRule",
    "ResourceNameRule",
    "Rule",
    "build_rules",
]
