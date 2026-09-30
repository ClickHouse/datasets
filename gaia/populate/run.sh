#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 96h
# The whole of Gaia DR3 gaia_source: 3,386 files, 0.75 TB packed, 1.8 billion stars. GAIA_FILES
# bounds a run to the first N files, which is how this dataset is loaded a piece at a time; the
# gaia_files ledger makes every run resume where the last one stopped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
gaia_load gaia_source gaia_files
log "done: $(table_rows gaia_source) stars from $(table_rows gaia_files) of 3386 files"
