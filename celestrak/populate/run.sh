#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# The catalog and one snapshot of the current elements. The history this dataset is for accumulates
# from update/run.sh afterwards; there is no archive of past element sets to backfill from.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
celestrak_load_satcat celestrak_satcat
celestrak_load_gp celestrak_gp
log "done: $(table_rows celestrak_satcat) cataloged objects, $(table_rows celestrak_gp) element sets"
