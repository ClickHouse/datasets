#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 120h
# disk: 20G
# Every ClickHouse binary there is: about 2,500 of them, 1.4 TB of executable, 1.4 trillion rows.
# The same code path the daily update uses - it loads whatever clickhouse_binary_versions does
# not have yet - so this is only the first, long run. Resumable at any point: a binary that did
# not finish has no versions row, and the next run clears what it left and loads it again.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

clickhouse_binary_run

log "done: $(table_rows clickhouse_binary_versions) binaries, $(table_rows clickhouse_binary_bytes) bytes"
