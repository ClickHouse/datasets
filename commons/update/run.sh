#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 3 10 * *
# timeout: 48h
# Monthly, on the tenth, because the commonswiki dump starts on the first and takes about a
# week to finish every table. The loader reads dumpstatus.json and takes the newest dump in
# which all six are `done`, so running early costs a month of freshness rather than a failure.
#
# Every table is replaced. There is no append: a file that was deleted, a category that was
# emptied and a page that was renamed all have to leave.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl lbzip2 python3
create_tables

commons_run

log "done: $(table_rows commons_files) files, $(table_rows commons_statements) statements"
