#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Loads the station list, the ski resorts and every year since 1900 (skipping years already present).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
load_stations
load_ski_resorts
this_year="$(date -u +%Y)"
# NOAA_RELOAD=1 empties the table first. Needed after a change to how a year is read - the
# table is a ReplacingMergeTree keyed on (station_id, date), so a re-read supersedes rows that
# land on the same key, and rows whose key was itself wrong would otherwise survive forever.
if [ "${NOAA_RELOAD:-0}" = 1 ]; then
    log "NOAA_RELOAD=1: emptying the table before reloading every year"
    ch_query "TRUNCATE TABLE \`$DB\`.noaa"
fi
present="$(ch_query "SELECT DISTINCT toYear(date) FROM \`$DB\`.noaa")"
# The years are listed from the bucket rather than counted from 1750, because the early ones
# are sparse: there is a 1750 and then nothing until 1763. `seq` over the range asked S3 for
# a file that was not there and the run died on the twelfth year with
#   Code: 499. Failed to get object info for key csv/by_year/1751.csv
for y in $(noaa_years); do
    if [ "$y" -lt "$this_year" ] && grep -qx "$y" <<<"$present"; then continue; fi
    log "loading year $y"
    load_year "$y"
done
log "done: $(table_rows noaa) rows"
