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
present="$(ch_query "SELECT DISTINCT toYear(timestamp) FROM \`$DB\`.ghcnh")"
for y in $(seq "${GHCNH_FROM_YEAR:-1901}" "$this_year"); do
    if [ "$y" -lt "$this_year" ] && grep -qx "$y" <<<"$present"; then continue; fi
    log "loading year $y"; ghcnh_load_year "$y"
done
