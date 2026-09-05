#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 5 * * *
# timeout: 6h
# NOAA updates the yearly files daily; reload the current year (and the previous one in January).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
[ "$(date -u +%d)" -gt 7 ] || load_stations
y="$(date -u +%Y)"
[ "$(date -u +%m)" != 01 ] || load_year $(( y - 1 ))
load_year "$y"
log "done: latest date $(ch_query "SELECT max(date) FROM \`$DB\`.noaa")"
