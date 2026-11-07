#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# Twelve congresses, eight bill types each: 96 zips, about 600 MB, a few minutes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
govinfo_load
log "done: $(table_rows govinfo_bills) bills, $(table_rows govinfo_bill_actions) actions"
