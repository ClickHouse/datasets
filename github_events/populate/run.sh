#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Backfills whole months from the S3 mirror of GH Archive, each month appended atomically through
# a staging table; resumes after the last complete month (max(file_time) is instant thanks to the
# projection).
#
# The mirror holds 2015-01 onwards, not 2011 - checked against the bucket, which has 8,760 files
# a year for 2015 through 2026 and nothing before. 2011-2014 exist only at data.gharchive.org and
# are left to the hourly path; set GHA_FROM to reach for them.
#
# The backfill stops where the collector starts. A month is loaded wholesale with no check
# against what is already there - that is what makes it fast - so it must not run over a month
# the firehose collector has been writing into, or every event the two have in common would be
# duplicated. The cutoff is taken from the table itself.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
# Before anything is loaded: the backfill filters against these tables like every other insert.
ghe_sync_deletions

month="$(ch_query "SELECT if(count() = 0, toDate('${GHA_FROM:-2015-01-01}'), toStartOfMonth(max(file_time)) + INTERVAL 1 MONTH) FROM \`$DB\`.github_events")"
# The earlier of "last complete month" and "the month before the collector's earliest row".
first_firehose="$(ch_query "SELECT if(count() = 0, toDate('2100-01-01'), toDate(min(file_time)))
                            FROM \`$DB\`.github_events WHERE source = 'firehose'")"
last_month="$(sql_scalar "least(toStartOfMonth(today() - INTERVAL 1 MONTH),
                                toStartOfMonth(toDate('$first_firehose')) - INTERVAL 1 MONTH)")"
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
        (file_time, gharchive_events, gharchive_new_events, gharchive_bytes, insert_query_id, loaded_at)
        SELECT file_time, count(), count(), 0, 'populate-$ym', now()
        FROM \`$DB\`.\`$s\` GROUP BY file_time"
    append_from_staging github_events "$s"
    log "month $ym: $(printf "%'d" "$rows") events"
    month="$(date_add "$month" '1 MONTH')"
done
log "backfill done up to $last_month; run update to catch up hour by hour"
