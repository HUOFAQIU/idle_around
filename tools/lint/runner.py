"""idle_around 的 lint 入口。"""

import argparse
import subprocess
import sys
import tomllib
from dataclasses import dataclass
from datetime import date
from fnmatch import fnmatch
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from config import LintConfig, load_config
from context import FileContext
from diagnostics import Diagnostic
from rules import Rule, build_rules

_DEFAULT_CONFIG = load_config()
FIRST_PARTY_ROOTS = _DEFAULT_CONFIG.first_party_roots
RELEVANT_SUFFIXES = _DEFAULT_CONFIG.relevant_suffixes
ALLOWLIST_PATH = Path(__file__).resolve().parent / "allowlist.toml"


@dataclass
class AllowEntry:
    rule: str
    path: str
    reason: str
    expires: date
    used: bool = False


def _is_first_party(
    root: Path, path: Path, config: LintConfig = _DEFAULT_CONFIG
) -> bool:
    try:
        relative = path.resolve().relative_to(root.resolve())
    except ValueError:
        return False
    as_posix = relative.as_posix()
    return any(
        as_posix == name or as_posix.startswith(f"{name}/")
        for name in config.first_party_roots
    )


def _collect_all(
    root: Path, config: LintConfig = _DEFAULT_CONFIG
) -> list[Path]:
    files: list[Path] = []
    for name in config.first_party_roots:
        base = root / name
        if not base.is_dir():
            continue
        for path in base.rglob("*"):
            if (
                path.is_file()
                and path.suffix.lower() in config.relevant_suffixes
            ):
                files.append(path)
    return sorted(files)


def _collect_staged(
    root: Path, config: LintConfig = _DEFAULT_CONFIG
) -> list[Path]:
    result = subprocess.run(
        [
            "git",
            "-C",
            str(root),
            "diff",
            "--cached",
            "--name-only",
            "--diff-filter=ACMR",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(result.stderr.strip() or "git diff 失败")

    files: list[Path] = []
    for line in result.stdout.splitlines():
        path = root / line
        if (
            path.is_file()
            and path.suffix.lower() in config.relevant_suffixes
            and _is_first_party(root, path, config)
        ):
            files.append(path)
    return sorted(set(files))


def _collect_given(
    root: Path, paths: list[str], config: LintConfig = _DEFAULT_CONFIG
) -> list[Path]:
    files: list[Path] = []
    for raw in paths:
        path = Path(raw)
        if not path.is_absolute():
            candidate = root / path
            path = candidate if candidate.exists() else Path.cwd() / path
        if (
            path.is_file()
            and path.suffix.lower() in config.relevant_suffixes
            and _is_first_party(root, path, config)
        ):
            files.append(path)
    return sorted(set(files))


def _load_allowlist(
    known_rules: set[str] | None = None,
    allowlist_path: Path | None = None,
) -> tuple[list[AllowEntry], list[Diagnostic]]:
    entries: list[AllowEntry] = []
    errors: list[Diagnostic] = []
    target_path = allowlist_path if allowlist_path is not None else ALLOWLIST_PATH
    if not target_path.is_file():
        return entries, errors

    data = tomllib.loads(target_path.read_text(encoding="utf-8"))
    for item in data.get("allow", []):
        rule = str(item.get("rule", "")).strip()
        pattern = str(item.get("path", "")).strip()
        reason = str(item.get("reason", "")).strip()
        expires_raw = str(item.get("expires", "")).strip()
        if not rule or not pattern or not reason or not expires_raw:
            errors.append(
                Diagnostic(
                    target_path,
                    1,
                    1,
                    "allowlist-invalid",
                    "例外必须同时写 rule、path、reason、expires",
                )
            )
            continue
        if known_rules is not None and rule not in known_rules:
            errors.append(
                Diagnostic(
                    target_path,
                    1,
                    1,
                    "allowlist-invalid",
                    f"例外引用了未知规则：{rule}",
                )
            )
            continue
        try:
            expires = date.fromisoformat(expires_raw)
        except ValueError:
            errors.append(
                Diagnostic(
                    target_path,
                    1,
                    1,
                    "allowlist-invalid",
                    f"expires 不是 YYYY-MM-DD：{expires_raw}",
                )
            )
            continue
        if expires < date.today():
            errors.append(
                Diagnostic(
                    target_path,
                    1,
                    1,
                    "allowlist-expired",
                    f"例外已过期：{rule} {pattern}",
                )
            )
            continue
        entries.append(AllowEntry(rule, pattern, reason, expires))
    return entries, errors


def _apply_allowlist(
    diagnostics: list[Diagnostic],
    entries: list[AllowEntry],
    root: Path,
    report_unused: bool,
) -> list[Diagnostic]:
    kept: list[Diagnostic] = []
    for diagnostic in diagnostics:
        try:
            relative = diagnostic.path.resolve().relative_to(root.resolve()).as_posix()
        except ValueError:
            kept.append(diagnostic)
            continue

        matched = False
        for entry in entries:
            if (
                entry.rule == diagnostic.rule_id
                and fnmatch(relative, entry.path)
            ):
                entry.used = True
                matched = True
                break
        if not matched:
            kept.append(diagnostic)

    if report_unused:
        for entry in entries:
            if not entry.used:
                kept.append(
                    Diagnostic(
                        ALLOWLIST_PATH,
                        1,
                        1,
                        "allowlist-unused",
                        f"例外没有命中，删除它：{entry.rule} {entry.path}",
                    )
                )
    return kept


def _collect_files(
    root: Path, args: argparse.Namespace, config: LintConfig = _DEFAULT_CONFIG
) -> list[Path]:
    if args.file:
        return _collect_given(root, args.file, config)
    if args.staged:
        return _collect_staged(root, config)
    return _collect_all(root, config)


def main(argv: list[str] | None = None) -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")

    parser = argparse.ArgumentParser(description="idle_around lint")
    parser.add_argument(
        "--root", default=str(Path(__file__).resolve().parents[2])
    )
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--staged", action="store_true")
    parser.add_argument("--file", action="append", default=[])
    parser.add_argument("--strict", action="store_true")
    parser.add_argument("--quiet", action="store_true")
    parser.add_argument("--list-rules", action="store_true")
    parser.add_argument("--rule", action="append", default=[])
    parser.add_argument("--with-index-meta", action="store_true")
    args = parser.parse_args(argv)

    root = Path(args.root).resolve()
    config = _DEFAULT_CONFIG
    rules = build_rules(root, config)

    if args.list_rules:
        for rule in rules:
            print(f"{rule.id}: {rule.description} ({rule.severity})")
        return 0

    all_known_rules = {rule.id for rule in rules}
    if args.rule:
        requested = set(args.rule)
        unknown = sorted(requested - all_known_rules)
        if unknown:
            print(f"未知规则：{', '.join(unknown)}", file=sys.stderr)
            return 2
        rules = [rule for rule in rules if rule.id in requested]

    files = _collect_files(root, args, config)
    if args.file and not files:
        if not args.quiet:
            print("没有需要检查的文件")
        if args.with_index_meta:
            import index_meta

            return 0 if index_meta.main(["--root", str(root)]) == 0 else 1
        return 0

    diagnostics: list[Diagnostic] = []
    for rule in rules:
        diagnostics.extend(rule.check_global())

    for path in files:
        applicable = [rule for rule in rules if rule.applies_to(path)]
        if not applicable:
            continue
        ctx, read_error = FileContext.from_path(path, root)
        if read_error is not None:
            diagnostics.append(read_error)
            continue
        assert ctx is not None
        for rule in applicable:
            diagnostics.extend(rule.check_context(ctx))

    entries, allow_errors = _load_allowlist(all_known_rules)
    diagnostics = allow_errors + _apply_allowlist(
        diagnostics,
        entries,
        root,
        report_unused=not (args.file or args.staged or args.rule),
    )
    if not files and not diagnostics:
        if not args.quiet:
            print("没有需要检查的文件")
        if args.with_index_meta:
            import index_meta

            return 0 if index_meta.main(["--root", str(root)]) == 0 else 1
        return 0
    diagnostics.sort(
        key=lambda item: (
            str(item.path).lower(),
            item.line,
            item.column,
            item.rule_id,
        )
    )

    errors = 0
    warnings = 0
    for diagnostic in diagnostics:
        print(diagnostic.format(root))
        if diagnostic.severity == "error":
            errors += 1
        else:
            warnings += 1

    if not args.quiet:
        print(f"\n检查 {len(files)} 个文件：{errors} 个错误，{warnings} 个警告")
    code_failed = bool(errors or (warnings and args.strict))
    meta_failed = False
    if args.with_index_meta:
        import index_meta

        meta_failed = index_meta.main(["--root", str(root)]) != 0
    return 1 if (code_failed or meta_failed) else 0


if __name__ == "__main__":
    raise SystemExit(main())
