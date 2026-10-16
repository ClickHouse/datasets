#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# Every daily file the Reverse Beacon Network has published, a month at a time. About 6,400 files,
# 22 GB compressed and 1.5-2 billion rows; safe to interrupt, the ledger remembers days.
#
#   RBN_JOBS=4        months in flight (default 4)
#   RBN_ONLY=202401   only this month
#
# A month rather than a day: a day is ~400,000 rows and 6,400 inserts of that size would spend most
# of their time on round trips. A month is thirty small zips fetched together and one insert, and it
# is still small enough to redo after an interruption.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    rbn_load_unit "$2"
    exit $?
fi

ensure_prereqs clickhouse curl unzip
create_tables

# How many days of each month the ledger has. A month is enqueued when it could have more days than
# the ledger holds - which is how the current month comes back every morning while the finished
# ones are never touched again.
done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT formatDateTime(month, '%Y%m') || ' ' || toString(length(days))
          FROM \`$DB\`.rbn_files FINAL" 2>/dev/null | sort -u > "$done_f" || : > "$done_f"

units=()
for ym in $(if [ -n "${RBN_ONLY:-}" ]; then tr ',' '\n' <<<"$RBN_ONLY"; else rbn_months; fi); do
    available="$(rbn_days "$ym" | wc -l)"
    [ "$available" -gt 0 ] || continue
    loaded="$(awk -v k="$ym " '$0 ~ "^" k {print $2}' "$done_f")"
    [ "${loaded:-0}" -ge "$available" ] && continue
    units+=("$ym")
done
[ ${#units[@]} -gt 0 ] || { log "every published day is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#units[@]} month(s) with days still to load, $RBN_JOBS at a time"
printf '%s\n' "${units[@]}" | xargs -P "$RBN_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows rbn_spots) rows"
