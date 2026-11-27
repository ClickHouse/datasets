#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 20 13 * * *
# timeout: 4h
# disk: 3G
# WFP regenerates the HDX files from its database - the recent years about weekly, older years
# every few weeks. Asking daily costs one CKAN request when nothing changed; when any file's
# last_modified moves, it is fetched and all four tables are rebuilt from the local copies.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

wfp_run "${WFP_FORCE:-0}"

log "done: $(table_rows wfp_food_prices) prices"
