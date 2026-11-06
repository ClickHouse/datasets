#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# The whole archive: 149 MB down, 11.7 million deliveries, a few minutes.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
zip="$WORK_DIR/all_json.zip"
fetch "$CRICSHEET_URL" "$zip"
cricsheet_load "$zip"
rm -f "$zip"
log "done: $(table_rows cricsheet_matches) matches, $(table_rows cricsheet_deliveries) deliveries"
