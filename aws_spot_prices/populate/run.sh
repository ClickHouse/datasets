#!/usr/bin/env bash
# runner: inline
# aws-role: worker
# mode: once
# timeout: 12h
# Loads the last 90 days (the maximum the API returns) day by day.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws jq
create_tables
cd "$WORK_DIR"
for i in $(seq 90 -1 0); do
    start="$(sql_scalar "formatDateTime(today() - $i, '%FT%TZ', 'UTC')")"
    end="$(sql_scalar "formatDateTime(today() - $i + INTERVAL 1 DAY - INTERVAL 1 SECOND, '%FT%TZ', 'UTC')")"
    log "fetching $start"
    spot_fetch "$start" "$end"
done
log "done: $(table_rows aws_spot_prices) rows"
