#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 * * * *
# timeout: 2h
# Loads every day after max(date) that Cisco has published.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"
last="$(ch_query "SELECT max(date) FROM \`$DB\`.cisco_umbrella")"
[ "$last" != "1970-01-01" ] || last="2017-01-17"
d="$(date_add "$last" '1 DAY')"
while [ "$d" \< "$(today_utc)" ]; do
    rc=0; umbrella_load_day "$d" || rc=$?
    if [ $rc = 2 ]; then
        if [ "$(sql_scalar "toDate('$d') < today() - 3")" = 1 ]; then warn "$d is not available; skipping"; ch_query "INSERT INTO \`$DB\`.cisco_umbrella VALUES ('$d', 0, '')"; else log "$d not published yet"; break; fi
    elif [ $rc != 0 ]; then die "failed to load $d"; fi
    log "loaded $d"
    d="$(date_add "$d" '1 DAY')"
done
