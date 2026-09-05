#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 2 * * *
# timeout: 6h
# BTS publishes a month about 2-3 months after its end; load every month after the last one in the table.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl unzip
create_tables
cd "$WORK_DIR"
m="$(ch_query "SELECT toStartOfMonth(max(FlightDate)) + INTERVAL 1 MONTH FROM \`$DB\`.ontime")"
[ "$m" != "1970-02-01" ] || die "table is empty; run populate first"
while [ "$m" \< "$(sql_scalar "toStartOfMonth(today())")" ]; do
    rc=0; ontime_load_month "$m" || rc=$?
    if [ $rc = 2 ]; then log "$m not published yet"; break; elif [ $rc != 0 ]; then die "failed to load $m"; fi
    log "loaded $m"
    m="$(date_add "$m" '1 MONTH')"
done
