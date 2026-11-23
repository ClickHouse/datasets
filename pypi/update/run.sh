#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 2 3 * *
# timeout: 36h
# disk: 120G
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

pypi_run

log "done: $(table_rows pypi_projects) projects, $(table_rows pypi_lines) lines"
