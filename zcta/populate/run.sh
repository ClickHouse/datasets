#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# disk: 40G
# Every TIGER/Line ZCTA vintage: 2012 to the current year, about 33,000 areas each.
#
# Resumable from zcta_files; a vintage already in the ledger is not fetched again.
#
#   ZCTA_FIRST=2020            only the 2020-census definition
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
zcta_backfill
log "done: $(table_rows zcta) areas across $(ch_query "SELECT count() FROM \`$DB\`.zcta_files FINAL") vintage(s)"
