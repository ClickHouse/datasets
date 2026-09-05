#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 500G
# mode: cron
# schedule: 0 14 * * *
# timeout: 12h
# Loads every day after max(timestamp) that the archive has published (usually the previous day).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl zstd
create_tables
cd "$WORK_DIR"
d="$(ch_query "SELECT toDate(max(timestamp)) + 1 FROM \`$DB\`.sensors")"
[ "$d" != "1970-01-02" ] || die "table is empty; run populate first"
while [ "$d" \< "$(today_utc)" ]; do
    rc=0; sensors_load_day "$d" || rc=$?
    if [ $rc = 2 ]; then [ "$(sql_scalar "toDate('$d') < today() - 3")" = 1 ] && warn "$d missing in the archive; skipping" || { log "$d not published yet"; break; }; fi
    d="$(date_add "$d" '1 DAY')"
done
