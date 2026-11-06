#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# The whole release, rebuilt from the current zip: 4.5 MB down, nine tables replaced, a minute.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
zip="$WORK_DIR/f1db-csv.zip"; dir="$WORK_DIR/csv"
fetch "$F1DB_RELEASE" "$zip"
rm -rf "$dir"; mkdir -p "$dir"
unzip -q -o "$zip" -d "$dir" || die "could not unpack the release"
f1db_load "$dir"
rm -rf "$dir" "$zip"
log "done: $(table_rows f1db_races) races, $(table_rows f1db_race_results) race results"
