"""项目 lint 规则注册表与向后兼容重导出。"""

from pathlib import Path

from config import LintConfig, load_config

from .base import Rule
from .comments import NoCommentsRule
from .invariants import ProjectInvariantsRule
from .paths import FILE_ACCESS_ALLOWED, FileAccessBoundaryRule, ModPathRule
from .references import BrokenResPathRule
from .style import InlineColorRule, ResourceNameRule


def build_rules(
    root: Path, config: LintConfig | None = None
) -> list[Rule]:
    from boundaries import DependencyBoundaryRule

    resolved = config if config is not None else load_config()
    return [
        NoCommentsRule(resolved),
        ResourceNameRule(),
        FileAccessBoundaryRule(resolved),
        ModPathRule(resolved),
        InlineColorRule(),
        BrokenResPathRule(),
        DependencyBoundaryRule(root),
        ProjectInvariantsRule(root),
    ]


__all__ = [
    "BrokenResPathRule",
    "FILE_ACCESS_ALLOWED",
    "FileAccessBoundaryRule",
    "InlineColorRule",
    "ModPathRule",
    "NoCommentsRule",
    "ProjectInvariantsRule",
    "ResourceNameRule",
    "Rule",
    "build_rules",
]
