#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
# Loads the yearly country archives from FIRMS_FROM_YEAR (default 2012, the start of VIIRS) to now; years already present are skipped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
this_year="$(date -u +%Y)"
present="$(ch_query "SELECT DISTINCT toYear(acq_date) FROM \`$DB\`.firms")"
for y in $(seq "${FIRMS_FROM_YEAR:-2012}" "$this_year"); do
    if [ "$y" -lt "$this_year" ] && grep -qx "$y" <<<"$present"; then continue; fi
    firms_load_year "$y"
done
