#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 9 * * *
# timeout: 2h
# disk: 2G
# The FAA regenerates the Releasable Aircraft Database every night at 23:30 US Central (05:30
# UTC); the zip has carried the files by 06:00. A run that finds the same MASTER.txt date as the
# last build stops after the download. Otherwise all seven tables are rebuilt and swapped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables

faa_run "${FAA_FORCE:-0}"

log "done: $(table_rows faa_aircraft) registered aircraft"
