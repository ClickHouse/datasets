#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 6 * * *
# timeout: 1h
# disk: 2G
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

homebrew_run

log "done: $(table_rows homebrew_formulae) formulae, $(table_rows homebrew_lines) lines"
