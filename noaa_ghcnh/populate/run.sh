#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 240h
# Loads every year from GHCNH_FROM_YEAR (default 1901) to now; years already present are skipped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
cd "$WORK_DIR"
this_year="$(date -u +%Y)"
# "Done" is a year whose every batch returned, which is what ghcnh_years records - not a year
# with any rows at all. The old test was `SELECT DISTINCT toYear(timestamp) FROM ghcnh`, so a
# year that loaded one of its 250 batches and then lost the writer was skipped for ever after.
done_years="$(ch_query "SELECT year FROM \`$DB\`.ghcnh_years FINAL WHERE batches_failed = 0")"
# Three years in a row that will not load is not weather. It is the writer gone, the disk full
# or NOAA refusing us, and carrying on means 120 more years of warnings and a table that looks
# loaded. The ledger holds what did land, so a re-run picks up where this stops.
fails=0
for y in $(seq "${GHCNH_FROM_YEAR:-1901}" "$this_year"); do
    if [ "$y" -lt "$this_year" ] && grep -qx "$y" <<<"$done_years"; then continue; fi
    log "loading year $y"
    if ghcnh_load_year "$y"; then
        fails=0
    else
        fails=$((fails + 1))
        [ "$fails" -lt 3 ] || die "three years in a row would not load; stopping. What is in
     ghcnh_years with batches_failed = 0 is complete, and a re-run continues from there."
    fi
done
