#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 20h
# Completes days of adsb.lol that `planes` holds only part of, by adding the rows that are missing.
#
#   lib/run.sh adsb topup --local -- 2026-11-22 2026-11-23 ...
#
# Written for the end of the Cloud import. It was taken while the upstream pipeline was still
# loading those days, so they arrived as fragments - 228,440 rows for 2026-11-26 where a day is
# about ninety million - and the ledger, seeded from the dates present, calls them loaded.
# Replacing them would mean a mutation over 167 billion rows sorted by place, not by date.
# Running it twice is safe: the second time nothing is missing.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws curl
[ $# -gt 0 ] || die "name the days to complete, as YYYY-MM-DD"
for d in "$@"; do [[ "$d" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "not a day: $d"; done
cd "$WORK_DIR"

days="$(printf "'%s'," "$@")"; days="${days%,}"
log "reading what planes holds of $*"
ch_query "DROP TABLE IF EXISTS \`$DB\`.adsb_topup_have"
ch_query "CREATE TABLE \`$DB\`.adsb_topup_have ENGINE = MergeTree ORDER BY (date, icao, time)
          SETTINGS disk = '$(dataset_disk)'
          AS SELECT date, icao, time FROM \`$DB\`.planes WHERE data_source = 'adsb.lol' AND date IN ($days)
          SETTINGS max_threads = 16"
failed=0
for d in "$@"; do
    rc=0; ADSB_TOPUP_DAY="$d" adsblol_load_day "$d" || rc=$?
    if [ "$rc" != 0 ]; then warn "adsb.lol $d: not completed (status $rc)"; failed=$((failed + 1)); continue; fi
    ch_query "INSERT INTO \`$DB\`.adsb_loads (data_source, unit, status, rows_loaded, note)
              SELECT 'adsb.lol', '$d', 'loaded', greatest(rows_loaded, $(ch_query "SELECT count() FROM \`$DB\`.adsb_topup_have WHERE date = '$d'")), 'completed from the archive'
              FROM \`$DB\`.adsb_loads FINAL WHERE data_source = 'adsb.lol' AND unit = '$d'"
done
ch_query "DROP TABLE IF EXISTS \`$DB\`.adsb_topup_have"
[ "$failed" = 0 ] || die "$failed day(s) were not completed"
log "done: $# day(s)"
