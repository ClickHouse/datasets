#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget
create_tables
ukpp_load
log "done: $(table_rows uk_price_paid) transactions"
