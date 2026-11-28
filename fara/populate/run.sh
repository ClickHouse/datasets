#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# disk: 1G
# The whole FARA register: four bulk CSVs from efile.fara.gov, 35 MB unzipped, into four tables.
# The same code path as the daily update, forced, so this exists to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

fara_run 1

log "done: $(table_rows fara_registrants) registrants, $(table_rows fara_foreign_principals) foreign principals"
