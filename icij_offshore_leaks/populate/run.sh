#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# disk: 2G
# The whole Offshore Leaks Database - 2 M nodes, 3.3 M relationships - from ICIJ's 73 MB CSV
# export. The same code path as the weekly update, forced, so this exists to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

icij_run 1

log "done: $(table_rows icij_offshore_leaks_nodes) nodes, $(table_rows icij_offshore_leaks_relationships) relationships"
