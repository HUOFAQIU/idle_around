"""独立报告去掉注释和空行后相同的连续代码，保留字符串和缩进。"""
from collections import defaultdict
from itertools import combinations

from context import FileContext


def duplicate_ranges(sources, minimum):
    windows = defaultdict(list)
    for path, lines in sources.items():
        for i in range(len(lines) - minimum + 1):
            key = tuple(text for _, text in lines[i:i + minimum])
            windows[key].append((path, i))

    for matches in windows.values():
        for (a, i), (b, j) in combinations(matches, 2):
            left, right = sources[a], sources[b]
            limit = min(len(left)-i, len(right)-j)
            if a == b:
                limit = min(limit, j-i)
            if limit < minimum or (i and j and left[i-1][1] == right[j-1][1]):
                continue
            length = minimum
            while length < limit and left[i+length][1] == right[j+length][1]:
                length += 1
            yield (length, a, left[i][0], left[i+length-1][0],
                   b, right[j][0], right[j+length-1][0])


def report_duplicates(root, paths, config):
    sources = {}
    failed = False
    for path in paths:
        relative = path.relative_to(root).as_posix()
        if path.suffix.lower() != ".gd" or relative in config.generated_files:
            continue
        ctx, error = FileContext.from_path(path, root)
        if error:
            print(error.format(root))
            failed = True
            continue
        sources[relative] = [(n, text.rstrip()) for n, text in ctx.code_lines if text.strip()]

    matches = sorted(duplicate_ranges(sources, config.quality.duplicate_lines), reverse=True)
    for length, a, start, end, b, other, last in matches:
        print(f"{length} 行  {a}:{start}-{end}  ↔  {b}:{other}-{last}")
    print(f"扫描 {len(sources)} 个脚本，发现 {len(matches)} 对重复片段")
    return int(failed)
