#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 * * *
# timeout: 6h
# disk: 30G
# OpenSanctions rebuilds the default collection several times a day; once a day is enough here,
# and costs 12 GB of download. The run asks the index for the current version and does nothing if
# the newest build already loaded it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

os_run "${OS_FORCE:-0}"

log "done: $(table_rows opensanctions_statements) statements, $(table_rows opensanctions_entities) entities, $(table_rows opensanctions_datasets) datasets"
