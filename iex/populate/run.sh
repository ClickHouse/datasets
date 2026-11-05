#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Every trading day IEX has published: 2,491 captures, 9.6 TB down, about five billion trades up.
# Two days with four workers, and safe to interrupt - the ledger records a day when it is in.
#
#   IEX_JOBS=4           days in flight (default 4)
#   IEX_FROM=20200101    start here instead of the beginning
#   IEX_TO=20201231      stop here
#   IEX_ONLY=20200316    just this day
#   IEX_REDO=1           ignore the ledger
#
# Disk is the constraint, not bandwidth. A recent capture is 14 GB gzipped and expands to a
# multiple of that in TSV, so each worker deletes its download before parsing and its TSVs before
# returning. Four workers peak at perhaps 120 GB; raising IEX_JOBS much past that fills the disk
# faster than ClickHouse drains it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    iex_load_day "$2"
    exit $?
fi

ensure_prereqs clickhouse curl wget python3
create_tables

iex_index "$WORK_DIR/hist.json" >/dev/null
log "the index lists $(iex_days_available | wc -l) $IEX_FEED day(s)"

done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT formatDateTime(date, '%Y%m%d') FROM \`$DB\`.iex_days FINAL WHERE feed = '$IEX_FEED'" \
    2>/dev/null | sort -u > "$done_f" || : > "$done_f"
[ "${IEX_REDO:-0}" = 1 ] && : > "$done_f"

units="$WORK_DIR/units.txt"; : > "$units"
for day in $(iex_days_available); do
    [ -z "${IEX_ONLY:-}" ] || [ "$day" = "$IEX_ONLY" ] || continue
    [ -z "${IEX_FROM:-}" ] || [ "$day" -ge "$IEX_FROM" ] || continue
    [ -z "${IEX_TO:-}" ]   || [ "$day" -le "$IEX_TO" ]   || continue
    grep -qx "$day" "$done_f" && continue
    echo "$day" >> "$units"
done

n="$(wc -l < "$units")"
[ "$n" -gt 0 ] || { log "every published day is already loaded"; exit 0; }
log "$n day(s) to load, $IEX_JOBS at a time"

export DATASETS_NO_LOCK=1
xargs -P "$IEX_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit < "$units" || true

log "done: $(table_rows iex_trades) trades, $(table_rows iex_events) events"
