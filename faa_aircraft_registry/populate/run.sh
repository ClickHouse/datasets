#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# disk: 2G
# The whole US civil aircraft register as the FAA published it last night: one 70 MB zip, seven
# fixed-width files, seven tables. The same code path as the daily update, forced, so this exists
# to be the first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables

faa_run 1

log "done: $(table_rows faa_aircraft) registered aircraft, $(table_rows faa_deregistered) cancelled registrations"
