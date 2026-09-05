#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Loads every day from AIS_FROM (default 2018-01-01), resuming from max(timestamp).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"
d="$(ch_query "SELECT if(count() = 0, toDate('${AIS_FROM:-2018-01-01}'), toDate(max(timestamp)) + 1) FROM \`$DB\`.ais_positions")"
while [ "$d" \< "$(today_utc)" ]; do
    rc=0; ais_load_day "$d" || rc=$?
    if [ $rc = 2 ]; then
        if [ "$(sql_scalar "toDate('$d') < today() - 120")" = 1 ]; then warn "$d not available; skipping"; else log "$d not published yet"; break; fi
    elif [ $rc != 0 ]; then die "failed to load $d"; fi
    [ "${d:8:2}" != 01 ] || log "loaded through $d ($(table_rows ais_positions) rows)"
    d="$(date_add "$d" '1 DAY')"
done
