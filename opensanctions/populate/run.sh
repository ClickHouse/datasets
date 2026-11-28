#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# disk: 30G
# The current OpenSanctions default collection: 38 M statements and 3.9 M entities from two exports
# of 12 GB together, and the catalogue of its ~500 sources. The same code path as the daily
# update, forced, so this exists to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

os_run 1

log "done: $(table_rows opensanctions_statements) statements, $(table_rows opensanctions_entities) entities, $(table_rows opensanctions_datasets) datasets"
