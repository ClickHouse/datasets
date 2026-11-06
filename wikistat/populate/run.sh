#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Backfills whole months from the S3 mirror of the original files (2015-05 onwards), each month appended atomically
# through a staging table. Resumes after the last complete month (max(time) is instant thanks to the projection).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
# Threads for the month-sized INSERT ... SELECT off the mirror. Sixteen is what this machine
# can do when nothing else is running, and twice it has not been: the writer's hard limit is
# lowered dynamically under memory pressure, and on 2026-11-03 and 2026-11-05 the backfill was
# the query the overcommit tracker chose to kill, at 42 GiB and 54 GiB. Lower it when something
# else large is loading.
WIKISTAT_THREADS="${WIKISTAT_THREADS:-16}"
ensure_prereqs clickhouse
create_tables
month="$(ch_query "SELECT if(count() = 0, toDate('${WIKISTAT_FROM:-2015-05-01}'), toStartOfMonth(max(time)) + INTERVAL 1 MONTH) FROM \`$DB\`.wikistat")"
last_month="$(sql_scalar "toStartOfMonth(today() - INTERVAL 1 MONTH)")"
while [ "$month" \< "$last_month" ] || [ "$month" = "$last_month" ]; do
    p="$(sql_scalar "toYYYYMM(toDate('$month'))")"
    log "loading month $p from the mirror"
    s="$(create_staging wikistat)"
    ch_query "INSERT INTO \`$DB\`.\`$s\` $(wikistat_select "s3('$WIKI_MIRROR/pageviews-$p*.gz', NOSIGN, LineAsString)") SETTINGS max_insert_threads = $WIKISTAT_THREADS, max_download_threads = $WIKISTAT_THREADS"
    append_from_staging wikistat "$s"
    month="$(date_add "$month" '1 MONTH')"
done
log "backfill done up to $last_month; run update to catch up hour by hour"
