#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# disk: 3G
# All of WFP's food prices since 1990: thirty-seven yearly CSVs and three reference lists from
# HDX, 600 MB, into four tables. The same code path as the daily update, forced, so this exists to
# be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

wfp_run 1

log "done: $(table_rows wfp_food_prices) prices in $(table_rows wfp_food_prices_markets) markets"
