#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# disk: 200G
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

go_run

log "done: $(table_rows go_modules) modules, $(table_rows go_lines) lines"
