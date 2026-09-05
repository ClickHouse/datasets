#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 128G
# disk: 1000G
# mode: cron
# schedule: 0 */6 * * *
# timeout: 20h
# Loads the next adsb.lol days and ADS-B Exchange months as they are published.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"
d="$(ch_query "SELECT max(date) + 1 FROM \`$DB\`.planes WHERE data_source = 'adsb.lol'")"
while [ "$d" \< "$(today_utc)" ]; do
    rc=0; adsblol_load_day "$d" || rc=$?
    if [ $rc = 2 ]; then
        if [ "$(sql_scalar "toDate('$d') < today() - 14")" = 1 ]; then warn "adsb.lol $d never published; skipping"; else log "adsb.lol $d not published yet"; break; fi
    fi
    d="$(date_add "$d" '1 DAY')"
done
m="$(ch_query "SELECT toStartOfMonth(max(date)) + INTERVAL 1 MONTH FROM \`$DB\`.planes WHERE data_source = 'adsbexchange'")"
while [ "$m" \< "$(sql_scalar "toStartOfMonth(today())")" ]; do
    rc=0; adsbexchange_load_month "$m" || rc=$?
    [ $rc != 2 ] || { log "adsbexchange $m not available yet"; break; }
    m="$(date_add "$m" '1 MONTH')"
done
