"""首方代码允许保留的注释：Inspector 文档、来源标注、生成文件，以及单行 # why:/# invariant: 契约标注。"""

from collections.abc import Iterable
import re

from config import load_config
from lexer import Comment, iter_comments

EXPORT_ANNOTATION = re.compile(r"^\s*@export")
EXPORT_NON_PROPERTY = re.compile(r"^\s*@export_(?:group|subgroup|category)\b")
PROVENANCE = re.compile(r"^##\s*@meta_(?:addon|author|license)\b")
CONTRACT_NOTE = re.compile(r"^#\s*(?:why|invariant):\s*\S")

_DEFAULT_CONFIG = load_config()
MAX_CONTRACT_LEN = _DEFAULT_CONFIG.max_contract_len
GENERATED_FILES = _DEFAULT_CONFIG.generated_files


def is_generated(
    relative_path: str, generated_files: frozenset[str] | None = None
) -> bool:
    targets = generated_files if generated_files is not None else GENERATED_FILES
    return relative_path in targets


def allowed_comment_lines(
    source: str,
    max_contract_len: int | None = None,
    comments: Iterable[Comment] | None = None,
) -> set[int]:
    limit = (
        max_contract_len if max_contract_len is not None else MAX_CONTRACT_LEN
    )
    lines = source.splitlines()
    allowed: set[int] = set()

    for index, line in enumerate(lines):
        if not EXPORT_ANNOTATION.match(line) or EXPORT_NON_PROPERTY.match(line):
            continue
        cursor = index - 1
        while cursor >= 0 and lines[cursor].strip().startswith("##"):
            allowed.add(cursor + 1)
            cursor -= 1

    scanned = comments if comments is not None else iter_comments(source)
    for comment in scanned:
        if PROVENANCE.match(comment.text):
            allowed.add(comment.line)
            continue
        if CONTRACT_NOTE.match(comment.text) and len(comment.text) <= limit:
            allowed.add(comment.line)
            continue
        prefix = lines[comment.line - 1][: comment.column - 1]
        if (
            comment.text.startswith("##")
            and prefix.strip()
            and EXPORT_ANNOTATION.match(prefix)
            and not EXPORT_NON_PROPERTY.match(prefix)
        ):
            allowed.add(comment.line)

    return allowed
