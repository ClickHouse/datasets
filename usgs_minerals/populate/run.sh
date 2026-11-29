#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# Loads every DS140 workbook (US historical statistics, ~92 commodities) and every DS896 workbook
# (world production by country, 6 commodities): about 190 requests including the media pages
# that hold the DS140 links, 5 MB, a few minutes. Staged and swapped, so it is safe to run again.
#
# Smoke tests only:
#   UM_ONLY=<regex>   load only the workbooks whose URL matches
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse python3 curl
create_tables
um_run
log "done: $(table_rows usgs_minerals_series) values from $(table_rows usgs_minerals_files) sheets"
