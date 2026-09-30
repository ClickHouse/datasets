#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 7 5 2,5,8,11 *
# timeout: 24h
# Quarterly, a few weeks after each quarter ends - Backblaze publishes Q1 at the end of April, and
# the same pattern since. Only archives absent from the ledger are fetched, so most runs find
# nothing and do nothing.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
backblaze_load backblaze_drive_stats backblaze_files
log "done: $(table_rows backblaze_files) archives held"
