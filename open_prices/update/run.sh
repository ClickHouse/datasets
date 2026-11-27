#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 50 10 * * *
# timeout: 2h
# disk: 1G
# Open Food Facts regenerates prices.parquet daily. One HEAD when the content hash has not
# changed; 83 MB and a whole-table replace when it has. Prices are edited and deleted upstream, so
# appending would keep rows Open Prices no longer has.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

open_prices_run "${OPEN_PRICES_FORCE:-0}"

log "done: $(table_rows open_prices) prices"
