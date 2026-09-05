#!/usr/bin/env bash
# runner: machine
# cpu: 32
# memory: 128G
# disk: 1000G
# mode: once
# timeout: 720h
# Backfills adsb.lol day by day from 2023-01-01 and ADS-B Exchange month by month from 2022-01, resuming from the table state.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget curl
create_tables
cd "$WORK_DIR"
d="$(ch_query "SELECT if(count() = 0, toDate('${ADSBLOL_FROM:-2023-01-01}'), max(date) + 1) FROM \`$DB\`.planes WHERE data_source = 'adsb.lol'")"
while [ "$d" \< "$(today_utc)" ]; do
    rc=0; adsblol_load_day "$d" || rc=$?
    [ $rc != 2 ] || warn "adsb.lol $d is not available"
    d="$(date_add "$d" '1 DAY')"
done
m="$(ch_query "SELECT if(count() = 0, toDate('${ADSBEXCHANGE_FROM:-2022-01-01}'), toStartOfMonth(max(date)) + INTERVAL 1 MONTH) FROM \`$DB\`.planes WHERE data_source = 'adsbexchange'")"
while [ "$m" \< "$(sql_scalar "toStartOfMonth(today())")" ]; do
    rc=0; adsbexchange_load_month "$m" || rc=$?
    [ $rc != 2 ] || warn "adsbexchange $m is not available"
    m="$(date_add "$m" '1 MONTH')"
done
log "done: $(table_rows planes) rows"
