#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# Microsoft's global building footprints: 30,344 files, 117 GB compressed, ~1.4 billion
# buildings. Days of work, resumable at file granularity - the ledger records whole files and a
# failed file undoes its own parts.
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
# Two columns, not a concatenation. Written as `country || '\t' || quadkey` the tab is inside a
# value, and TSV output escapes it to the two characters backslash-t - so nothing ever matched
# the real tab Python builds, every file looked unloaded, and the whole set reloaded on top of
# itself. The ledger hid it, being a ReplacingMergeTree keyed on exactly (country, quadkey):
# the ledger deduplicated while the data table doubled. Selecting two columns puts the tab
# between fields, where it is a separator rather than data.
done_f="$WORK_DIR/loaded.tsv"
ch_query "SELECT country, quadkey FROM \`$DB\`.microsoft_buildings_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"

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
