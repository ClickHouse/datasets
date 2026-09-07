#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Loads the whole catalog a month at a time. USGS_FROM pins the start (the catalog thins out quickly
# before 1960 - there are a few thousand events a year, mostly large ones, back to 1900).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
from="${USGS_FROM:-1900-01-01}"
last="$(sql_scalar "toStartOfMonth(today()) + INTERVAL 1 MONTH")"
s="$(create_staging usgs_earthquakes)"
usgs_load_months "$s" "$from" "$last"
replace_from_staging usgs_earthquakes "$s"
log "done: $(table_rows usgs_earthquakes) events, $(ch_query "SELECT toDate32(min(time)) || ' .. ' || toDate32(max(time)) FROM \`$DB\`.usgs_earthquakes")"
