#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Backfills whole months from the S3 mirror of GH Archive (2011-02 onwards), one partition per month; resumable.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
month="${GHA_FROM:-2011-02-01}"
last_month="$(sql_scalar "toStartOfMonth(today() - INTERVAL 1 MONTH)")"
while [ "$month" \< "$last_month" ] || [ "$month" = "$last_month" ]; do
    p="$(sql_scalar "toYYYYMM(toDate('$month'))")"
    if [ "$(ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = 'github_events' AND active AND partition = '$p'")" = 0 ]; then
        log "loading month $p from the mirror"
        s="$(create_staging github_events)"
        ch_query "INSERT INTO \`$DB\`.\`$s\` $(gha_select "s3('$GHA_MIRROR/$(sql_scalar "formatDateTime(toDate('$month'), '%Y-%m')")-*.json.gz', NOSIGN, JSONEachRow, '$GHA_STRUCT')" "parseDateTimeBestEffort(replaceRegexpOne(_file, '^(\\\\d+-\\\\d+-\\\\d+)-(\\\\d+)\\\\.json\\\\.gz\$', '\\\\1 \\\\2:00:00'))")
            SETTINGS $GHA_SETTINGS, max_insert_threads = 16, max_download_threads = 16"
        ch_query "ALTER TABLE \`$DB\`.github_events REPLACE PARTITION $p FROM \`$DB\`.\`$s\`"
        ch_query "DROP TABLE \`$DB\`.\`$s\` SYNC"
    fi
    month="$(date_add "$month" '1 MONTH')"
done
log "backfill done up to $last_month; run update to catch up hour by hour"
