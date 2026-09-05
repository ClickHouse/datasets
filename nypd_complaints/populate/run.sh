#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget
create_tables
nypd_load
log "done: $(table_rows nypd_complaints) complaints"
