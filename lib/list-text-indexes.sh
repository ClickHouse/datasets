#!/usr/bin/env bash
# Prints the markdown table of every column that has a text index, to keep README.md in sync.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
python3 - "$REPO_ROOT" <<'PY'
import collections, glob, os, re, sys
found = collections.defaultdict(list)
for path in sorted(glob.glob(os.path.join(sys.argv[1], "*", "*.sql"))):
    sql = re.sub(r"^\s*--.*$", "", open(path).read(), flags=re.M)
    columns = re.findall(r"\bINDEX\s+\w+\s*\(?\s*`?(\w+)`?\s*\)?\s+TYPE\s+text\b", sql)
    if columns:
        found[os.path.basename(os.path.dirname(path))].append((os.path.basename(path)[:-4], columns))
print("| Dataset | Indexed columns |\n|---|---|")
for dataset, tables in sorted(found.items()):
    cell = "<br>".join(f"`{t}`: " + ", ".join(f"`{c}`" for c in cs) for t, cs in tables)
    print(f"| [{dataset}]({dataset}/) | {cell} |")
PY
