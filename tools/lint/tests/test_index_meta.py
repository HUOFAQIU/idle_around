"""docs/ 自动元数据扫描与 docs/INDEX.md 路由校验的单元测试。"""

import sys
import tempfile
import unittest
from pathlib import Path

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
        kind: str = "实现",
        status: str = "有效",
        date_str: str = "2026-11-24",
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
        self.write_doc("指南/bar.md", kind="指南", status="有效", date_str="2026-11-23")
        (self.root / "scripts").mkdir()
        (self.root / "scripts" / "foo.gd").write_text("", encoding="utf-8")
        self.write_index([("测试", "`架构/foo.md`、`指南/bar.md`", "`scripts/foo.gd`、`scripts/*.gd`")])
        self.assertEqual(check_index(self.root), [])

    def test_unlisted_doc_is_still_checked_for_header(self) -> None:
        self.write_index([])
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
        self.write_index([("测试", "`架构/foo.md`", "`scripts/foo.gd`、`GameFlow`、`test_api.gd::run`")])
        self.assertEqual(check_index(self.root), [])

    def test_parent_code_entry_is_reported(self) -> None:
        self.write_doc("架构/foo.md")
        self.write_index([("测试", "`架构/foo.md`", "`/Scripts/foo.gd`、`../outsider.gd`")])
        errors = check_index(self.root)
        self.assertEqual(len(errors), 2)
        self.assertTrue(all("仓库相对路径" in error for error in errors))

    def test_absolute_route_target_is_reported(self) -> None:
        self.write_doc("架构/foo.md")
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


if __name__ == "__main__":
    unittest.main()
