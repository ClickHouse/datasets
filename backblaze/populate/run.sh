#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# All 45 archives, 2013 to now, about 35 GB packed. BACKBLAZE_ARCHIVES bounds a run to the first N
# not yet loaded; the backblaze_files ledger makes every run resume where the last stopped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
backblaze_load backblaze_drive_stats backblaze_files
log "done: $(table_rows backblaze_drive_stats) drive-days from $(table_rows backblaze_files) archives"
