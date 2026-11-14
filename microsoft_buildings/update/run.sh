#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 3 * * 6
# timeout: 96h
# Weekly. Picks up any file the index lists that is not in the ledger yet, which is normally
# nothing: Microsoft reissues the whole collection a few times a year rather than adding to it,
# and a new release is refused by msb_guard_release rather than mixed in.
#
#   MSB_JOBS=2                   files in flight (default 2)
#   MSB_ONLY=Japan,Germany       only these regions
#   MSB_LIMIT=50                 stop after this many files (for a first look)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    msb_load_file "$2" "$3" "$4"
    exit $?
fi

ensure_prereqs clickhouse curl wget gzip
create_tables
index="$(msb_index "$WORK_DIR/dataset-links.csv")"
msb_guard_release "$index"

# What is already in, as "country<TAB>quadkey", so the comparison is a plain join on sorted text
# rather than 30,000 round trips.
# Two columns, not one string with a tab in it. `SELECT country || '\t' || quadkey` builds a
# value that contains a tab, and TabSeparated output escapes a tab inside a value as the two
# characters \t - so every line came back as `Japan\t1330231` with a backslash in it, matched
# nothing in the Python set, and the update decided all 30,344 files were new. It reloaded the
# entire collection on top of itself on 2026-11-14 and the table went from 1,410,074,164 rows
# to exactly twice that. Letting the format put the separator in is the whole fix.
done_f="$WORK_DIR/loaded.tsv"
ch_query "SELECT country, quadkey FROM \`$DB\`.microsoft_buildings_files FINAL FORMAT TabSeparated" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"

todo="$WORK_DIR/todo.tsv"; : > "$todo"
python3 - "$index" "$done_f" "${MSB_ONLY:-}" "${MSB_LIMIT:-0}" >> "$todo" <<'PY'
import csv, sys
index, done_path, only, limit = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
want = {s.strip() for s in only.split(",") if s.strip()}
done = set()
with open(done_path) as f:
    for line in f:
        done.add(line.rstrip("\n"))
n = 0
with open(index, newline="") as f:
    for r in csv.DictReader(f):
        loc, qk, url = r["Location"].strip(), r["QuadKey"].strip(), r["Url"].strip()
        if not loc or not qk or not url:
            continue
        if want and loc not in want:
            continue
        if f"{loc}\t{qk}" in done:
            continue
        print(f"{loc}\t{qk}\t{url}")
        n += 1
        if limit and n >= limit:
            break
PY

count="$(wc -l < "$todo")"
[ "$count" -gt 0 ] || { log "every file in the index is already loaded"; exit 0; }
log "$count file(s) to load, $MSB_JOBS at a time"

export DATASETS_NO_LOCK=1
awk -F'\t' '{print $1, $2, $3}' "$todo" \
    | xargs -P "$MSB_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows microsoft_buildings) buildings across $(table_rows microsoft_buildings_files) files"
