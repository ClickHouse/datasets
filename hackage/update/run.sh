#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 5 * * 6
# timeout: 4h
# disk: 10G
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

hackage_run

log "done: $(table_rows hackage_packages) packages, $(table_rows hackage_lines) lines"
