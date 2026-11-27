#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Loads every yearly price archive since 2007 - all twenty of them, 460 MB zipped - and builds
# the five tables from them. The same function does the nightly update; see lib.sh for why the
# dataset is rebuilt rather than appended to. FFP_FROM=<year> narrows it, for a smoke test only.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl wget unzip
create_tables
ffp_build
log "done: $(table_rows fr_fuel_prices) price reports at $(ch_query "SELECT uniqExact(station_id) FROM \`$DB\`.fr_fuel_prices_stations") stations, years $(ch_query "SELECT min(year) || '-' || max(year) FROM \`$DB\`.fr_fuel_prices_files")"
