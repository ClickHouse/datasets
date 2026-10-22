#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Backfills whole months from the S3 mirror of GH Archive, each month appended atomically through
# a staging table; resumes after the last complete month (max(file_time) is instant thanks to the
# projection).
#
# THE MIRROR HOLDS 2015-01 ONWARDS, not 2011 - checked against the bucket, which has 8,760 files
# a year for 2015 through 2026 and nothing before. 2011-2014 exist only at data.gharchive.org and
# are left to the hourly path; set GHA_FROM to reach for them.
#
# THE BACKFILL STOPS WHERE THE MERGE BEGINS. From 2026-09-06 there is a second archive to merge
# in, and that is hour-by-hour work with a ledger behind it, so this loader hands over to update
# at the start of the month OpenDigger begins in rather than loading those months single-sourced.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables

month="$(ch_query "SELECT if(count() = 0, toDate('${GHA_FROM:-2015-01-01}'), toStartOfMonth(max(file_time)) + INTERVAL 1 MONTH) FROM \`$DB\`.github_events")"
# The earlier of "last complete month" and "the month before the merged era starts".
last_month="$(sql_scalar "least(toStartOfMonth(today() - INTERVAL 1 MONTH),
                                toStartOfMonth(toDate('$GHE_OD_FROM')) - INTERVAL 1 MONTH)")"
[ "$month" \> "$last_month" ] && { log "nothing to backfill before $last_month; run update"; exit 0; }

while [ "$month" \< "$last_month" ] || [ "$month" = "$last_month" ]; do
    ym="$(sql_scalar "formatDateTime(toDate('$month'), '%Y-%m')")"
    log "loading month $ym from the mirror"
    s="$(create_staging github_events)"
    if ! ch_query "INSERT INTO \`$DB\`.\`$s\` $(gha_select "s3('$GHA_MIRROR/$ym-*.json.gz', NOSIGN, JSONEachRow, '$GHA_STRUCT')" "parseDateTimeBestEffort(replaceRegexpOne(_file, '^(\\\\d+-\\\\d+-\\\\d+)-(\\\\d+)\\\\.json\\\\.gz\$', '\\\\1 \\\\2:00:00'))" gharchive)
            SETTINGS $GHA_SETTINGS, max_insert_threads = 16, max_download_threads = 16"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "month $ym failed to load"
    fi
    rows="$(table_rows "$s")"
    [ "${rows:-0}" -gt 0 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "month $ym produced no rows; the mirror may not cover it"; }
    # The ledger, one row an hour, taken from what actually staged - so every hour of the table
    # is accounted for and not just the merged ones.
    ch_query "INSERT INTO \`$DB\`.github_events_hours
        (file_time, sources, gharchive_events, opendigger_events, overlap_events, merged_events,
         opendigger_pending, gharchive_bytes, opendigger_bytes, insert_query_id, loaded_at)
        SELECT file_time, ['gharchive'], count(), 0, 0, count(), 0, 0, 0, 'populate-$ym', now()
        FROM \`$DB\`.\`$s\` GROUP BY file_time"
    append_from_staging github_events "$s"
    log "month $ym: $(printf "%'d" "$rows") events"
    month="$(date_add "$month" '1 MONTH')"
done
log "backfill done up to $last_month; run update to catch up hour by hour and merge OpenDigger"
