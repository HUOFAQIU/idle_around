"""Lint 统一配置加载器（读取 tools/lint/lint.toml）。"""

import tomllib
from dataclasses import dataclass
from pathlib import Path

CONFIG_PATH = Path(__file__).resolve().parent / "lint.toml"

DEFAULT_FIRST_PARTY_ROOTS = (
    "scripts",
    "main",
    "game",
    "godot_gas",
    "windows",
    "base_mods",
    "engine_tools",
    "tools",
)
DEFAULT_RELEVANT_SUFFIXES = frozenset({".gd", ".tscn", ".tres"})
DEFAULT_GENERATED_FILES = frozenset({"godot_gas/gameplay_tags.gd"})
DEFAULT_MAX_CONTRACT_LEN = 120
DEFAULT_FILE_ACCESS_ALLOWED = (
    "scripts/save/",
    "scripts/mod/",
    "scripts/debug/",
    "engine_tools/modkit/",
)
DEFAULT_MOD_PATH_FILES = frozenset({"scripts/mod/mod_paths.gd"})
DEFAULT_MOD_PATH_PREFIXES = ("engine_tools/modkit/",)


@dataclass(frozen=True)
class QualityLimits:
    max_function_lines: int = 60
    max_file_lines: int = 600
    max_nesting: int = 4
    max_parameters: int = 5
    max_line_length: int = 99
    max_cyclomatic_complexity: int = 10
    max_consecutive_blank_lines: int = 2
    duplicate_lines: int = 15

    def __post_init__(self):
        for name, value in vars(self).items():
            if type(value) is not int or value < 1:
                raise ValueError(f"quality.{name} 必须是正整数")


@dataclass(frozen=True)
class LintConfig:
    quality: QualityLimits = QualityLimits()
    first_party_roots: tuple[str, ...] = DEFAULT_FIRST_PARTY_ROOTS
    relevant_suffixes: frozenset[str] = DEFAULT_RELEVANT_SUFFIXES
    generated_files: frozenset[str] = DEFAULT_GENERATED_FILES
    max_contract_len: int = DEFAULT_MAX_CONTRACT_LEN
    file_access_allowed: tuple[str, ...] = DEFAULT_FILE_ACCESS_ALLOWED
    file_access_allowed_files: frozenset[str] = frozenset()
    mod_path_allowed_files: frozenset[str] = DEFAULT_MOD_PATH_FILES
    mod_path_allowed_prefixes: tuple[str, ...] = DEFAULT_MOD_PATH_PREFIXES


def load_config(config_path: Path | None = None) -> LintConfig:
    path = config_path if config_path is not None else CONFIG_PATH
    if not path.is_file():
        return LintConfig()

    data = tomllib.loads(path.read_text(encoding="utf-8"))
    scan = data.get("scan", {})
    comments = data.get("comments", {})
    file_access = data.get("file_access", {})
    mod_path = data.get("mod_path", {})

    return LintConfig(
        quality=QualityLimits(**data.get("quality", {})),
        first_party_roots=tuple(
            str(item)
            for item in scan.get("first_party_roots", DEFAULT_FIRST_PARTY_ROOTS)
        ),
        relevant_suffixes=frozenset(
            str(item).lower()
            for item in scan.get("relevant_suffixes", DEFAULT_RELEVANT_SUFFIXES)
        ),
        generated_files=frozenset(
            str(item)
            for item in comments.get("generated_files", DEFAULT_GENERATED_FILES)
        ),
        max_contract_len=int(
            comments.get("max_contract_len", DEFAULT_MAX_CONTRACT_LEN)
        ),
        file_access_allowed_files=frozenset(
            str(item) for item in file_access.get("allowed_files", [])
        ),
        file_access_allowed=tuple(
            str(item)
            for item in file_access.get(
                "allowed_prefixes", DEFAULT_FILE_ACCESS_ALLOWED
            )
        ),
        mod_path_allowed_files=frozenset(
            str(item)
            for item in mod_path.get("allowed_files", DEFAULT_MOD_PATH_FILES)
        ),
        mod_path_allowed_prefixes=tuple(
            str(item)
            for item in mod_path.get(
                "allowed_prefixes", DEFAULT_MOD_PATH_PREFIXES
            )
        ),
    )
