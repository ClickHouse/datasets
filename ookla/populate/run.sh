#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# All 64 published files, read straight out of Ookla's public bucket with NOSIGN. ~15.7 GB of
# Parquet and ~300 million rows; a file is a unit of work and the ledger makes it resumable.
#
#   OOKLA_JOBS=4    files in flight (default 4)
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    ookla_load_unit "$2" "$3" "$4"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables

done_f="$WORK_DIR/done.txt"
ch_query "SELECT type || ' ' || toString(toYear(quarter_start)) || ' ' || toString(toQuarter(quarter_start)) FROM \`$DB\`.ookla_files FINAL" \
    2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units=()
while read -r type year q; do
    [ -n "$type" ] || continue
    grep -qx "$type $year $q" "$done_f" && continue
    units+=("$type $year $q")
done < <(ookla_units)
[ ${#units[@]} -gt 0 ] || { log "every quarter is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#units[@]} file(s) to load, $OOKLA_JOBS at a time"
printf '%s\n' "${units[@]}" | xargs -P "$OOKLA_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows ookla_performance) rows"
