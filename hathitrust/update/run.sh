#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 8 * * *
# timeout: 3h
# disk: 5G
# HathiTrust writes the full file on the first of the month, early morning US Eastern. This asks
# daily and does nothing - one small JSON request - until a full file appears that is not loaded.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

ht_run

log "done: $(table_rows hathitrust_volumes) volumes"
