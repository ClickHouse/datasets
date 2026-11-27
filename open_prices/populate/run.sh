#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# disk: 1G
# One export, one table. The same code path as the daily update, forced, so this exists only to
# be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

open_prices_run 1

log "done: $(table_rows open_prices) prices"
