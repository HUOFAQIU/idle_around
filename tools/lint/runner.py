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
from dependency.rule import DependencyBoundaryRule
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


def _extend_graph(
    rule: DependencyBoundaryRule, root: Path, paths: list[Path]
) -> list[Diagnostic]:
    errors = []
    for path in paths:
        ctx, error = FileContext.from_path(path, root)
        if error:
            errors.append(error)
        elif ctx is not None:
            rule.graph.add(rule.scanner.scan(ctx))
    return errors


def _query_dependencies(root: Path, args: argparse.Namespace) -> int:
    rule = DependencyBoundaryRule(root)
    findings = rule.check_global()
    findings.extend(_extend_graph(rule, root, _collect_all(root)))
    if args.cycles:
        findings.extend(rule.cycle_diagnostics(show_members=True))
        if not findings and not args.quiet:
            print("未发现依赖循环")
    else:
        raw = args.deps if args.deps is not None else args.dependents
        path = root / raw.removeprefix("res://")
        try:
            relative = path.resolve().relative_to(root).as_posix()
        except ValueError:
            print(f"查询路径超出项目目录：{raw}", file=sys.stderr)
            return 2
        graph = rule.graph
        if not path.is_file() and relative not in graph.reverse:
            print(f"找不到文件：{raw}", file=sys.stderr)
            return 2
        refs = (graph.forward if args.deps else graph.reverse).get(relative, [])
        for ref in sorted(refs, key=lambda r: (r.source, r.line, r.column, r.target)):
            print(f"{ref.source}:{ref.line}:{ref.column} → {ref.target} [{ref.kind}] {ref.spelling}")
        if not refs and not args.quiet:
            print(f"{relative} 无直接{'依赖' if args.deps else '引用者'}")
    for finding in findings:
        print(finding.format(root))
    return int(any(d.severity == "error" or args.strict for d in findings))


def main(argv: list[str] | None = None) -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")

    parser = argparse.ArgumentParser(description="idle_around lint")
    parser.add_argument(
        "--root", default=str(Path(__file__).resolve().parents[2])
    )
    scope = parser.add_mutually_exclusive_group()
    scope.add_argument("--all", action="store_true")
    scope.add_argument("--deps", metavar="FILE", help="查询文件的直接依赖")
    scope.add_argument("--dependents", metavar="FILE", help="查询直接引用该文件的位置")
    scope.add_argument("--cycles", action="store_true", help="列出静态加载、文件引用和模块循环")
    scope.add_argument("--staged", action="store_true")
    scope.add_argument("--file", action="append", default=[])
    parser.add_argument("--strict", action="store_true")
    parser.add_argument("--quiet", action="store_true")
    parser.add_argument("--list-rules", action="store_true")
    parser.add_argument("--rule", action="append", default=[])
    parser.add_argument("--skip-rule", action="append", default=[], help="按 ID 跳过规则或规则组")
    parser.add_argument("--with-index-meta", action="store_true")
    args = parser.parse_args(argv)

    root = Path(args.root).resolve()
    if args.deps is not None or args.dependents is not None or args.cycles:
        if args.rule or args.skip_rule or args.list_rules or args.with_index_meta:
            parser.error("依赖查询不能与规则筛选、规则列表或索引检查混用")
        return _query_dependencies(root, args)
    config = _DEFAULT_CONFIG
    rules = build_rules(root, config)

    if args.list_rules:
        for rule in rules:
            level = "group" if rule.subrules else rule.severity
            print(f"{rule.id}: {rule.description} ({level})")
            for key, sub in rule.subrules.items():
                print(f"  {key}: {sub.description} ({sub.severity})")
        return 0

    groups = {rule.id: set(rule.subrules) or {rule.id} for rule in rules}
    all_known_rules = set().union(*groups.values())
    unknown = sorted(set(args.rule + args.skip_rule) - all_known_rules - groups.keys())
    if unknown:
        print(f"未知规则：{', '.join(unknown)}", file=sys.stderr)
        return 2

    def expand(names: list[str]) -> set[str]:
        return {key for name in names for key in groups.get(name, {name})}

    selected_ids = (expand(args.rule) if args.rule else all_known_rules) - expand(args.skip_rule)
    rules = [rule for rule in rules if groups[rule.id] & selected_ids]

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

    for rule in rules:
        if isinstance(rule, DependencyBoundaryRule) and files:
            selected = None
            if args.file or args.staged:
                # 补齐未改动文件的边，只对涉及选中文件的循环发出诊断。
                selected = {path.resolve().relative_to(root).as_posix() for path in files}
                remaining = [p for p in _collect_all(root) if p.relative_to(root).as_posix() not in selected]
                diagnostics.extend(_extend_graph(rule, root, remaining))
            diagnostics.extend(rule.cycle_diagnostics(selected))

    excluded_ids = all_known_rules - selected_ids
    diagnostics = [d for d in diagnostics if d.rule_id not in excluded_ids]
    entries, allow_errors = _load_allowlist(all_known_rules)
    diagnostics = allow_errors + _apply_allowlist(
        diagnostics,
        entries,
        root,
        report_unused=not (args.file or args.staged or args.rule or args.skip_rule),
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
