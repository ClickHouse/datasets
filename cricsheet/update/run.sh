#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 5 * * *
# timeout: 4h
# Cricsheet publishes continuously, so the whole archive is replaced daily - it is only a few
# minutes, and there is no incremental form to use instead.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables
zip="$WORK_DIR/all_json.zip"
FETCH_FORCE=1 fetch "$CRICSHEET_URL" "$zip"
cricsheet_load "$zip"
rm -f "$zip"
log "done: $(table_rows cricsheet_matches) matches, $(table_rows cricsheet_deliveries) deliveries"
