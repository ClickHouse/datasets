#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Loads the station list and every year since 1900 (skipping years already present).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
load_stations
this_year="$(date -u +%Y)"
present="$(ch_query "SELECT DISTINCT toYear(date) FROM \`$DB\`.noaa")"
for y in $(seq 1900 "$this_year"); do
    if [ "$y" -lt "$this_year" ] && grep -qx "$y" <<<"$present"; then continue; fi
    log "loading year $y"
    load_year "$y"
done
log "done: $(table_rows noaa) rows"
