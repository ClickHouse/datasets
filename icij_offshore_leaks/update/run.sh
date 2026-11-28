#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 15 6 * * 1
# timeout: 2h
# disk: 2G
# ICIJ regenerates the export now and then - corrections, and new leaks every year or two - under
# the same URL. Once a week costs one HEAD request; the table is rebuilt only when the zip's ETag
# differs from the one the newest build recorded.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

icij_run "${ICIJ_FORCE:-0}"

log "done: $(table_rows icij_offshore_leaks_nodes) nodes, $(table_rows icij_offshore_leaks_relationships) relationships"
