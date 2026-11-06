#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# 80 MB off figshare, 3.25 million events, a couple of minutes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
dir="$WORK_DIR/src"
soccer_fetch "$dir"
soccer_load "$dir"
rm -rf "$dir"
log "done: $(table_rows soccer_events) events over $(table_rows soccer_matches) matches"
