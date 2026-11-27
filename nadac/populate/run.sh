#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 4h
# disk: 5G
# Every weekly NADAC list since 2013-11: fourteen yearly CSVs from data.medicaid.gov, 1.7 GB,
# read into one table. The same code path as the daily update, forced, so this exists to be the
# first run.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

nadac_run 1

log "done: $(table_rows nadac) weekly prices"
