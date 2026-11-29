#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 35 6 9 * *
# timeout: 1h
# Monthly full reload. The USGS revises DS140 workbooks one commodity at a time, a few a year,
# replacing the file under a new name (ds140-copper-2020.xlsx); there is no feed of revisions, so
# the cheapest correct check is the reload itself - 5 MB, a few minutes, staged and swapped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl
create_tables
um_run
log "done: $(table_rows usgs_minerals_series) values from $(table_rows usgs_minerals_files) sheets"
