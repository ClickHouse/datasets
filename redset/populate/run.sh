#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Two parquet files read straight out of Amazon's public bucket with NOSIGN, 441 million rows.
# The provisioned file is loaded in instance-id ranges so that a dropped connection costs a slice
# rather than the whole 17 GB.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse
create_tables
redset_load redset_queries
log "done: $(table_rows redset_queries) queries"
