#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# The whole archive from one zip: six tables, 18.5 million plays, about ten minutes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip python3
create_tables
retrosheet_run
log "done: $(table_rows retrosheet_games) games, $(table_rows retrosheet_plays) plays"
