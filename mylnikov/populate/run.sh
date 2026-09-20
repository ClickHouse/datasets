#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# Both dumps, ~10 GB between them. There is nothing to update: the last dump is from December 2019.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget
create_tables
s="$(create_staging mylnikov_wifi)"
mylnikov_load_wifi "$s"
replace_from_staging mylnikov_wifi "$s"
log "wifi: $(table_rows mylnikov_wifi) access points"
s="$(create_staging mylnikov_cells)"
mylnikov_load_cells "$s"
replace_from_staging mylnikov_cells "$s"
log "done: $(table_rows mylnikov_wifi) access points, $(table_rows mylnikov_cells) cells"
