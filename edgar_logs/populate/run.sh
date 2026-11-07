#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# The full archive: 2003-02-14 to 2017-06-30, about 5,200 daily files, 1.5 TB zipped and roughly
# 100 billion requests. The SEC stopped publishing these logs after June 2017, so this is all there
# will ever be.
#
# The default used to be the last complete quarter, on the grounds that the whole thing was more
# than the collection was for. It is not: a partial log is worse than no log, because every count
# taken from it is wrong in a way that does not announce itself. EDGAR_FROM and EDGAR_TO still
# narrow it for a test.
#
# Days are loaded in order, one INSERT each, and the load resumes from edgar_logs_days - so this
# can be stopped and restarted for as long as it takes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
from="${EDGAR_FROM:-$EDGAR_FIRST_DAY}"
to="${EDGAR_TO:-$EDGAR_LAST_DAY}"
[ "$from" \> "$EDGAR_FIRST_DAY" ] || from="$EDGAR_FIRST_DAY"
[ "$to" \< "$EDGAR_LAST_DAY" ] || to="$EDGAR_LAST_DAY"

# An interrupted run leaves at most one half-written day - they are loaded in order, one INSERT each.
# edgar_load_day deals with it: the day is missing from `edgar_logs_days`, so it is loaded again, and
# the rows the dead INSERT left are removed first by the parts it created. Nothing here has to guess,
# and nothing whole is thrown away to be safe - which is what dropping the surrounding month used to
# cost.

# The CIK-to-name lookup first: it is one small file, and it is what makes the log readable.
edgar_load_filers edgar_filers

log "loading $from .. $to"
edgar_load_range edgar_logs "$from" "$to"
log "done: $(table_rows edgar_logs) requests, $(ch_query "SELECT toDate(min(time)) || ' .. ' || toDate(max(time)) FROM \`$DB\`.edgar_logs")"
