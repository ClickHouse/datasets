#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 30 5 12 * *
# timeout: 1h
# Monthly. USWTDB refreshes about quarterly and a release restates the whole database -
# corrections to old turbines, removals of ones that turned out not to exist - so there is
# nothing incremental to do and this is simply the populate script on a schedule.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip
create_tables
zip="$WORK_DIR/uswtdb.zip"; dir="$WORK_DIR/uswtdb"
fetch "$USWTDB_URL" "$zip"
rm -rf "$dir"; mkdir -p "$dir"
unzip -o -q -j "$zip" '*.csv' -d "$dir" || die "could not unpack the release"
csv="$(ls "$dir"/*.csv 2>/dev/null | head -1)"
[ -n "$csv" ] || die "the zip contained no CSV"
log "release $(basename "$csv" .csv)"
uswtdb_load "$csv"
rm -rf "$dir" "$zip"
log "done: $(table_rows us_wind_turbines) turbines"
