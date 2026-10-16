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
comm -23 "$keys_f" "$done_f" > "$WORK_DIR/todo.txt"
n="$(wc -l < "$WORK_DIR/todo.txt")"
[ "$n" -gt 0 ] || { log "every object is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "$n object(s) to load, $MLAB_JOBS at a time"
xargs -a "$WORK_DIR/todo.txt" -P "$MLAB_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows mlab_daily_stats) rows"
