#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# Every monthly file WSPRnet has published: 219 of them, 195 GB compressed, about twelve billion
# rows. Safe to interrupt - the ledger records whole months and a half-loaded month drops the parts
# its own insert wrote on the way out.
#
#   WSPR_JOBS=2            months in flight (default 2)
#   WSPR_ONLY=2015-06,...  only these months
#
# Newest first, so that the months anyone is likely to ask for arrive in the first hour rather than
# after the 2008-2015 tail. The order only matters while the backfill is running; `time` leads the
# sort key either way, so the finished table reads the same whichever end it was filled from.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

if [ "${1:-}" = "--unit" ]; then
    wspr_load_month "$2"
    exit $?
fi

ensure_prereqs clickhouse curl
create_tables

done_f="$WORK_DIR/loaded.txt"
ch_query "SELECT formatDateTime(month, '%Y-%m') FROM \`$DB\`.wspr_files FINAL" 2>/dev/null \
    | sort -u > "$done_f" || : > "$done_f"

mapfile -t todo < <(
    if [ -n "${WSPR_ONLY:-}" ]; then tr ',' '\n' <<<"$WSPR_ONLY"; else wspr_index | cut -f1 | sort -r; fi \
    | grep -vxFf "$done_f" || true
)
[ ${#todo[@]} -gt 0 ] || { log "every published month is already loaded"; exit 0; }

export DATASETS_NO_LOCK=1
log "${#todo[@]} month(s) to load, $WSPR_JOBS at a time"
printf '%s\n' "${todo[@]}" | xargs -P "$WSPR_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
log "done: $(table_rows wspr_spots) rows"
