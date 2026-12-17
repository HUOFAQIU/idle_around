"""docs/ 自动元数据扫描与 docs/INDEX.md 路由校验的单元测试。"""

from datetime import datetime, timezone
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from index_meta import check_index


class IndexMetaTest(unittest.TestCase):
    def setUp(self) -> None:
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        (self.root / "docs").mkdir()

    def tearDown(self) -> None:
        self.temp.cleanup()

    def write_doc(
        self,
        name: str,
        kind: str = "系统导航",
        status: str = "现行",
        date_str: str = "2020-11-24",
        *,
        extra_header: str = "",
        body: str = "",
    ) -> None:
        path = self.root / "docs" / name
        path.parent.mkdir(parents=True, exist_ok=True)
        content = f"# 文档\n\n> 类型：{kind} | 状态：{status} | 核对：{date_str}\n"
        if extra_header:
            content += extra_header.rstrip("\n") + "\n"
        if body:
            content += "\n" + body
        path.write_text(content, encoding="utf-8")

    def write_index(self, routes: list[tuple[str, str, str]]) -> None:
        lines = [
            "# 文档索引",
            "",
            "## 需求 → 文档 / 代码",
            "",
            "| 你要做什么 | 先读 | 代码入口 |",
            "|---|---|---|",
        ]
        for task, docs, code in routes:
            lines.append(f"| {task} | {docs} | {code} |")
        (self.root / "docs" / "INDEX.md").write_text("\n".join(lines) + "\n", encoding="utf-8")

    def test_valid_docs_and_routes_pass(self) -> None:
        self.write_doc("架构/foo.md")
        self.write_doc("指南/bar.md", kind="开发规范")
        (self.root / "scripts").mkdir()
        (self.root / "scripts" / "foo.gd").write_text("", encoding="utf-8")
        self.write_index([("测试", "`架构/foo.md`、`指南/bar.md`", "`scripts/foo.gd`、`scripts/*.gd`")])
        self.assertEqual(check_index(self.root), [])

    def test_unlisted_doc_is_still_checked_for_header(self) -> None:
        self.write_index([("测试", "`架构/orphan.md`", "—")])
        bad = self.root / "docs" / "架构" / "orphan.md"
        bad.parent.mkdir(parents=True, exist_ok=True)
        bad.write_text("# 缺头文档\n\n只有正文\n", encoding="utf-8")
        errors = check_index(self.root)
        self.assertEqual(len(errors), 1)
        self.assertIn("docs/架构/orphan.md", errors[0])
        self.assertIn("文档头缺少", errors[0])

    def test_invalid_date_format_is_reported(self) -> None:
        self.write_doc("架构/foo.md", date_str="2026/11/24")
        self.write_index([("测试", "`架构/foo.md`", "—")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 1)
        self.assertIn("YYYY-MM-DD", errors[0])

    def test_broken_route_target_is_reported(self) -> None:
        self.write_index([("测试", "`架构/missing.md`", "—")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 1)
        self.assertIn("路由目标不存在", errors[0])

    def test_broken_code_entry_is_reported(self) -> None:
        self.write_doc("架构/foo.md")
        self.write_index([("测试", "`架构/foo.md`", "`scripts/missing.gd`")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 1)
        self.assertIn("代码入口不存在", errors[0])

    def test_non_path_code_entry_is_ignored(self) -> None:
        self.write_doc("架构/foo.md")
        (self.root / "scripts").mkdir()
        (self.root / "scripts" / "foo.gd").write_text("", encoding="utf-8")
        self.write_index([("测试", "`架构/foo.md`", "`scripts/foo.gd`、`GameFlow`")])
        self.assertEqual(check_index(self.root), [])

    def test_parent_code_entry_is_reported(self) -> None:
        self.write_doc("架构/foo.md")
        self.write_index([("测试", "`架构/foo.md`", "`/Scripts/foo.gd`、`../outsider.gd`")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 2)
        self.assertTrue(all("仓库相对路径" in error for error in errors))

    def test_absolute_route_target_is_reported(self) -> None:
        self.write_doc("架构/foo.md", status="草案")
        self.write_index([("测试", "`/架构/foo.md`", "—")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 1)
        self.assertIn("路由目标必须是仓库相对路径", errors[0])

    def test_strict_budget_flags_oversized_doc(self) -> None:
        self.write_doc("架构/big.md", body="\n".join(f"line {i}" for i in range(210)))
        self.write_index([("大文档", "`架构/big.md`", "—")])
        self.assertEqual(check_index(self.root), [])
        errors = check_index(self.root, strict_budget=True)
        self.assertTrue(any("超出行数上限" in e for e in errors))

    def test_broken_header_code_and_related_refs_are_reported(self) -> None:
        self.write_doc(
            "架构/foo.md",
            extra_header="> 代码：`game/battle/missing.gd`\n> 相关：`架构/nope.md`",
        )
        self.write_index([("测试", "`架构/foo.md`", "—")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 2)
        self.assertTrue(any("文档头代码路径不存在" in e for e in errors))
        self.assertTrue(any("文档头相关文档不存在" in e for e in errors))

    def test_broken_body_repo_path_is_reported_and_exceptions_ignored(self) -> None:
        (self.root / "windows" / "Battle" / "shaders").mkdir(parents=True)
        (self.root / "windows" / "Battle" / "shaders" / "lit_unit.gdshader").write_text("", encoding="utf-8")
        body = "\n".join(
            [
                "正常引用：`windows/Battle/shaders/lit_unit.gdshader`",
                "通配符引用：`game/battle/*.gd`、`base_mods/core/souls/<id>/`",
                "已删除旧文件：`game/battle/battle_grid.gd`",
                "```",
                "`game/battle/in_fence_missing.gd`",
                "```",
                "真实断链：`game/battle/actually_missing.gd`",
            ]
        )
        self.write_doc("架构/foo.md", body=body)
        self.write_index([("测试", "`架构/foo.md`", "—")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 1)
        self.assertIn("actually_missing.gd", errors[0])

    def test_agents_md_valid_repo_path_passes(self) -> None:
        (self.root / "tools").mkdir()
        (self.root / "tools" / "check.sh").touch()
        (self.root / "AGENTS.md").write_text("运行 `tools/check.sh`\n", encoding="utf-8")
        self.assertEqual(check_index(self.root), [])

    def test_agents_md_missing_repo_path_is_reported(self) -> None:
        (self.root / "AGENTS.md").write_text("运行 `tools/missing.sh`\n", encoding="utf-8")
        errors = check_index(self.root)
        self.assertEqual(len(errors), 1)
        self.assertIn("AGENTS.md", errors[0])
        self.assertIn("tools/missing.sh", errors[0])

    def test_empty_docs_dir_without_index_passes(self) -> None:
        self.assertEqual(check_index(self.root), [])

    def test_docs_present_without_index_fails(self) -> None:
        self.write_doc("架构/foo.md")
        errors = check_index(self.root)
        self.assertEqual(len(errors), 1)
        self.assertIn("缺少文档入口文件", errors[0])

    def test_local_links_in_index_agents_and_body(self) -> None:
        self.write_doc("a.md", body=(
            "[有效](a.md#标题) [外部](https://example.org) [坏](missing.md)\n"
            "`[代码](ignored.md)`\n~~~\n[忽略](ignored.md)\n~~~"
        ))
        self.write_index([("[任务](bad.md)", "[正文](a.md)", "—")])
        (self.root / "AGENTS.md").write_text("[入口](docs/no.md)", encoding="utf-8")
        errors = check_index(self.root)
        self.assertEqual(len(errors), 3, errors)
        for ref in ("missing.md", "bad.md", "docs/no.md"):
            self.assertTrue(any(ref in e for e in errors))

    def test_relative_links_resolve_from_document_directory(self) -> None:
        self.write_doc("sub/a.md", body=(
            "[有效](a.md#标题) [带空格](b%20(1).md) [越界](../a.md) [绝对](C:/a.md)"
        ))
        self.write_doc("sub/b (1).md", status="草案")
        self.write_index([("任务", "[阅读](sub/a.md)", "—")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 2, errors)
        self.assertTrue(all("上级目录" in error for error in errors))

    def test_empty_or_malformed_route_table(self) -> None:
        self.write_index([])
        self.assertTrue(any("有效路由" in e for e in check_index(self.root)))
        self.write_doc("a.md")
        self.write_index([("阅读", "`a.md`", "—")])
        index = self.root / "docs/INDEX.md"
        original = index.read_text(encoding="utf-8")
        for old in ("需求", "先读", "|---|", "`a.md`"):
            with self.subTest(old=old):
                index.write_text(original.replace(old, "坏"), encoding="utf-8")
                self.assertTrue(any("有效路由" in e for e in check_index(self.root)))

    def test_only_current_navigation_requires_listing(self) -> None:
        self.write_doc("a.md")
        self.write_doc("lost.md")
        self.write_doc("draft.md", status="草案")
        self.write_doc("old.md", status="废弃")
        self.write_doc("log.md", kind="决策记录")
        self.write_doc("ref.md", kind="参考资料")
        self.write_index([("阅读", "`a.md`", "—")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 1, errors)
        self.assertIn("lost.md", errors[0])

    def test_function_refs_in_header_route_and_body(self) -> None:
        (self.root / "api.gd").write_text(
            'static func run(): pass\n# func fake(): pass\nvar s = """\nfunc fake(): pass\n"""\n',
            encoding="utf-8",
        )
        self.write_doc("a.md", extra_header="> 代码：`api.gd::run`",
                       body="`api.gd::fake` 和 `api.gd::gone`")
        self.write_index([("阅读", "`a.md`", "`api.gd::missing`")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 3, errors)
        self.assertTrue(all("函数不存在" in e for e in errors))

    def test_scenarios_use_registered_case_names(self) -> None:
        base = self.root / "tools/scenarios"
        (base / "cases").mkdir(parents=True)
        (base / "run.gd").write_text(
            'const CASES: Array[GDScript] = [preload("res://tools/scenarios/cases/file.gd")]',
            encoding="utf-8",
        )
        for name, case in (("file", "real"), ("extra", "unused")):
            (base / f"cases/{name}.gd").write_text(
                f'func case_name() -> StringName:\n    return &"{case}"\n', encoding="utf-8"
            )
        self.write_doc("a.md", body=(
            "`scenario:real` `scenario:file` `scenario:unused`\n"
            "```bash\nbash tools/check.sh --scenario real deleted\n```"
        ))
        self.write_index([("阅读", "`a.md`", "—")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 3, errors)
        for name in ("file", "unused", "deleted"):
            self.assertTrue(any(e.endswith(name) for e in errors))

    def test_date_changes_at_beijing_midnight(self) -> None:
        self.write_doc("a.md", date_str="2026-12-15")
        self.write_index([("阅读", "`a.md`", "—")])
        with patch("index_meta.datetime") as clock:
            instant = datetime(2026, 12, 14, 15, 59, 59, tzinfo=timezone.utc)
            clock.now.side_effect = lambda tz: instant.astimezone(tz)
            self.assertTrue(any("未来日期" in e for e in check_index(self.root)))
            instant = datetime(2026, 12, 14, 16, 0, tzinfo=timezone.utc)
            self.assertEqual(check_index(self.root), [])

    def test_unknown_metadata_and_future_date(self) -> None:
        self.write_doc("a.md", kind="任意", status="未知", date_str="9999-12-31")
        self.write_index([("阅读", "`a.md`", "—")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 3, errors)
        for hint in ("类型", "状态", "未来日期"):
            self.assertTrue(any(hint in e for e in errors))


if __name__ == "__main__":
    unittest.main()
