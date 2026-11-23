#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 1 10 * *
# timeout: 48h
# disk: 320G
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

npm_run

log "done: $(table_rows npm_packages) packages, $(table_rows npm_lines) lines"
