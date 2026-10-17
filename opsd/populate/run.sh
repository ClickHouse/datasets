#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# The whole OPSD hourly package: one 130 MB CSV, 298 measurement columns, ~15 million rows after
# the unpivot. The dataset is frozen at 2020-09-30, so this runs once and is done.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3
create_tables
csv="$WORK_DIR/time_series_60min_singleindex.csv"
fetch "$OPSD_URL" "$csv"
opsd_load "$csv"
rm -f "$csv"
log "done: $(table_rows opsd) rows"
