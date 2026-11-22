#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 5 * * 5
# timeout: 12h
# disk: 40G
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

rubygems_run

log "done: $(table_rows rubygems_gems) gems, $(table_rows rubygems_lines) lines"
