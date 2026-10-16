#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Every published statistics object: one per scope per year, tens of thousands of them, read
# anonymously out of M-Lab's bucket.
#
#   MLAB_JOBS=8   objects in flight
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    mlab_load_unit "$2"
    exit $?
fi

ensure_prereqs clickhouse curl python3
create_tables

done_f="$WORK_DIR/done.txt"
ch_query "SELECT key FROM \`$DB\`.mlab_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"
keys_f="$WORK_DIR/keys.txt"
mlab_keys | sort -u > "$keys_f"
comm -23 "$keys_f" "$done_f" > "$WORK_DIR/remaining.txt"

# Ordered coarsest scope first, and filtered to MLAB_SCOPES. The bucket is a full cross product of
# geography and AS - the city x AS slices alone are 1.37 million of its 2.1 million objects, for
# samples that are often a handful of tests - so the aggregations people actually ask for land
# first and the long tail follows.
: > "$WORK_DIR/todo.txt"
for scope in $MLAB_SCOPES; do
    # Fields are 1-indexed here: $1 is 'v0', $NF the file name, $(NF-1) the year. The geographic
    # components run from $2 up to the year, or up to 'asn' in a cross-product path.
    awk -v want="$scope" -F/ '
        {
            asn_at = 0
            for (i = 2; i <= NF - 2; i++) if ($i == "asn") { asn_at = i; break }
            gend = (asn_at ? asn_at : NF - 1)
            gcount = gend - 2
            if (asn_at == 2) s = "asn"
            else {
                base = (gcount == 1 ? "continent" : gcount == 2 ? "country" : gcount == 3 ? "region" : "city")
                s = asn_at ? base "_asn" : base
            }
            if (s == want) print
        }' "$WORK_DIR/remaining.txt" >> "$WORK_DIR/todo.txt"
done
n="$(wc -l < "$WORK_DIR/todo.txt")"
[ "$n" -gt 0 ] || { log "every object is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "$n object(s) to load, $MLAB_JOBS at a time"
xargs -a "$WORK_DIR/todo.txt" -P "$MLAB_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows mlab_daily_stats) rows"
