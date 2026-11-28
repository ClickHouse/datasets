#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 7 5 * *
# timeout: 6h
# disk: 10G
# Both datasets are frozen - ICEWS ended in April 2023, and POLECAT's record has not changed since
# August 2024 - but either record can still gain a version. Once a month this reads the two
# Dataverse records (two small requests) and rebuilds a table only if its version has moved.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

icews_build polecat_events "$POLECAT_DOI" "${ICEWS_FORCE:-0}"
icews_build icews_events "$ICEWS_DOI" "${ICEWS_FORCE:-0}"

log "done: $(table_rows icews_events) ICEWS events, $(table_rows polecat_events) POLECAT events"
