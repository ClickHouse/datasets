#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 19 * * *
# timeout: 4h
# disk: 5G
# GLEIF republishes the golden copy at 00:00, 08:00 and 16:00 UTC; the 16:00 files were on the
# server by 18:30 on 2026-11-28. Once a day is enough for a register that changes by about 12,000
# records a day: each run asks the publishes API, and rebuilds a table only when its publish date
# differs from the one its newest build was made from. The mapping files are checked the same way.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

gleif_run "${GLEIF_FORCE:-0}"

log "done: $(table_rows gleif_lei) LEIs, $(table_rows gleif_relationships) relationships, $(table_rows gleif_reporting_exceptions) reporting exceptions, $(table_rows gleif_lei_mappings) identifier mappings"
