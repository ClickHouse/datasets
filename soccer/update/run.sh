#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 1 * *
# timeout: 2h
# The release is the finished artefact of a 2019 paper and has not changed since. This runs
# monthly to notice if it ever does, and costs 80 MB when it does not.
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
