#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 200G
# mode: once
# timeout: 24h
# The first crawl (the same as a daily update).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl parallel
create_tables
crawl_day
log "done: $(table_rows minicrawl) pages"
