#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 40 7 * * *
# timeout: 24h
# GLAM recomputes as new builds land, so yesterday's answer for a live metric is stale today.
# The ledger is cleared for metrics that had data - those get asked again - while the tens of
# thousands that returned nothing stay recorded, which is what keeps a daily run cheap.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl
create_tables
ch_query "ALTER TABLE \`$DB\`.glam_requests DELETE WHERE rows_loaded > 0" 2>/dev/null \
    || log "could not clear the answered metrics; this run will only fill gaps"
exec "$DATASET_DIR/populate/run.sh"
