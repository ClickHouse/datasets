#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 4 * * 2
# timeout: 1h
# f1db cuts a release after each race weekend, and every release restates the whole history, so
# an update is the same work as a populate: download the current zip and replace the tables.
# Tuesdays, which is after the European races and after f1db has usually published.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
zip="$WORK_DIR/f1db-csv.zip"; dir="$WORK_DIR/csv"
FETCH_FORCE=1 fetch "$F1DB_RELEASE" "$zip"
rm -rf "$dir"; mkdir -p "$dir"
unzip -q -o "$zip" -d "$dir" || die "could not unpack the release"
f1db_load "$dir"
rm -rf "$dir" "$zip"
log "done: $(table_rows f1db_races) races"
