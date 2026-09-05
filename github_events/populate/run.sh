#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Backfills whole months from the S3 mirror of GH Archive (2011-02 onwards), each month appended atomically through
# a staging table; resumes after the last complete month (max(file_time) is instant thanks to the projection).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
month="$(ch_query "SELECT if(count() = 0, toDate('${GHA_FROM:-2011-02-01}'), toStartOfMonth(max(file_time)) + INTERVAL 1 MONTH) FROM \`$DB\`.github_events")"
last_month="$(sql_scalar "toStartOfMonth(today() - INTERVAL 1 MONTH)")"
while [ "$month" \< "$last_month" ] || [ "$month" = "$last_month" ]; do
    p="$(sql_scalar "toYYYYMM(toDate('$month'))")"
    {
        log "loading month $p from the mirror"
        s="$(create_staging github_events)"
        ch_query "INSERT INTO \`$DB\`.\`$s\` $(gha_select "s3('$GHA_MIRROR/$(sql_scalar "formatDateTime(toDate('$month'), '%Y-%m')")-*.json.gz', NOSIGN, JSONEachRow, '$GHA_STRUCT')" "parseDateTimeBestEffort(replaceRegexpOne(_file, '^(\\\\d+-\\\\d+-\\\\d+)-(\\\\d+)\\\\.json\\\\.gz\$', '\\\\1 \\\\2:00:00'))")
            SETTINGS $GHA_SETTINGS, max_insert_threads = 16, max_download_threads = 16"
        append_from_staging github_events "$s"
    }
    month="$(date_add "$month" '1 MONTH')"
done
log "backfill done up to $last_month; run update to catch up hour by hour"
