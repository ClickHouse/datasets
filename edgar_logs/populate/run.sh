#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# The full archive is 2003-02-14 to 2017-06-30 - about 5,200 daily files, 1.5 TB zipped and roughly
# 100 billion requests. That is more than this collection is for, so the default is the last complete
# quarter; EDGAR_FROM and EDGAR_TO widen it, and the load is resumable because each day asks the table
# whether it is already there.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
from="${EDGAR_FROM:-2017-04-01}"
to="${EDGAR_TO:-$EDGAR_LAST_DAY}"
[ "$from" \> "$EDGAR_FIRST_DAY" ] || from="$EDGAR_FIRST_DAY"
[ "$to" \< "$EDGAR_LAST_DAY" ] || to="$EDGAR_LAST_DAY"

# Days are loaded in order and each is one INSERT, so the newest day present is the only one that can
# be half-written by an interrupted run - and the resume check only asks whether a day has any rows at
# all, which a half-written day does. It has to go, and on a plain_rewritable disk a lightweight DELETE
# is not available (mutations are unsupported), so the unit is the partition it sits in: one month.
# Reloading up to a month is the price of a load that is safe to kill at any point. EDGAR_KEEP=1 skips
# it when you know the last run finished cleanly - which is what filling a gap in a complete window
# wants.
if [ "${EDGAR_KEEP:-0}" != 1 ]; then
    partial="$(ch_query "SELECT ifNull(toString(max(toYYYYMM(time))), '')
        FROM \`$DB\`.edgar_logs WHERE time >= toDate('$from') AND time < toDate('$to') + 1")"
    if [ -n "$partial" ]; then
        log "discarding partition $partial, whose last day may be half-written"
        ch_query "ALTER TABLE \`$DB\`.edgar_logs DROP PARTITION $partial"
    fi
fi

log "loading $from .. $to"
edgar_load_range edgar_logs "$from" "$to"
log "done: $(table_rows edgar_logs) requests, $(ch_query "SELECT toDate(min(time)) || ' .. ' || toDate(max(time)) FROM \`$DB\`.edgar_logs")"
