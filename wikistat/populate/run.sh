#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Backfills whole months from the S3 mirror of the original files (2015-05 onwards), one partition per month.
# Months already present are skipped, so the script is resumable; the hourly updater continues from max(time).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
month="${WIKISTAT_FROM:-2015-05-01}"
last_month="$(sql_scalar "toStartOfMonth(today() - INTERVAL 1 MONTH)")"
while [ "$month" \< "$last_month" ] || [ "$month" = "$last_month" ]; do
    p="$(sql_scalar "toYYYYMM(toDate('$month'))")"
    if [ "$(ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = 'wikistat' AND active AND partition = '$p'")" = 0 ]; then
        log "loading month $p from the mirror"
        s="$(create_staging wikistat)"
        ch_query "INSERT INTO \`$DB\`.\`$s\` $(wikistat_select "s3('$WIKI_MIRROR/pageviews-$p*.gz', NOSIGN, LineAsString)") SETTINGS max_insert_threads = 16, max_download_threads = 16"
        ch_query "ALTER TABLE \`$DB\`.wikistat REPLACE PARTITION $p FROM \`$DB\`.\`$s\`"
        ch_query "DROP TABLE \`$DB\`.\`$s\` SYNC"
    fi
    month="$(date_add "$month" '1 MONTH')"
done
log "backfill done up to $last_month; run update to catch up hour by hour"
