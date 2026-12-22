#!/usr/bin/env bash
# Prints the markdown tables of README.md, to keep it in sync with the repository.
#
#   lib/list-datasets.sh                 every dataset: name, title, tables, update mode
#   lib/list-datasets.sh text-indexes    every column that has a text index
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
if [ "${1:-}" = text-indexes ]; then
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
    exit
fi
printf '| Dataset | Description | Tables | Updates |\n|---|---|---|---|\n'
for d in "$REPO_ROOT"/*/; do
    d="${d%/}"; n="$(basename "$d")"
    [ -f "$d/README.md" ] && [ -f "$d/populate/run.sh" ] || continue
    title="$(sed -n '1s/^# //p' "$d/README.md")"
    tables="$(ls "$d"/*.sql 2>/dev/null | xargs -n1 basename | sed 's/\.sql$//; s/.*/`&`/' | paste -sd, | sed 's/,/, /g')"
    # 142 of Gaia's tables are one per DR4 product; their names are in products.tsv.
    [ "$n" != gaia ] || tables='`gaia_files`, `gaia_source`, `dr4_files` and 142 `dr4_*` tables (one per DR4 product, see [gaia/dr4/products.tsv](gaia/dr4/products.tsv))'
    if [ -f "$d/update/run.sh" ]; then
        mode="$(script_meta "$d/update/run.sh" mode)"; sched="$(script_meta "$d/update/run.sh" schedule)"
        case "$mode" in daemon) upd="continuous" ;; cron) upd="cron \`$sched\`" ;; *) upd="manual" ;; esac
    else upd="static"; fi
    printf '| [%s](%s/) | %s | %s | %s |\n' "$n" "$n" "$title" "$tables" "$upd"
done
