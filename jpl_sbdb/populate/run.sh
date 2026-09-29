#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# The whole catalog, eight serial requests of 200,000 bodies each.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
sbdb_load jpl_sbdb_bodies
log "done: $(table_rows jpl_sbdb_bodies) small bodies"
