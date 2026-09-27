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

# An interrupted run leaves at most one half-written day - they are loaded in order, one INSERT each.
# edgar_load_day deals with it: the day is missing from `edgar_logs_days`, so it is loaded again, and
# the rows the dead INSERT left are removed first by the parts it created. Nothing here has to guess,
# and nothing whole is thrown away to be safe - which is what dropping the surrounding month used to
# cost.

log "loading $from .. $to"
edgar_load_range edgar_logs "$from" "$to"
log "done: $(table_rows edgar_logs) requests, $(ch_query "SELECT toDate(min(time)) || ' .. ' || toDate(max(time)) FROM \`$DB\`.edgar_logs")"
