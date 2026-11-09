#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 7 * *
# timeout: 12h
# The Census Bureau publishes one TIGER/Line vintage a year, usually in the autumn. This
# looks once a month for a year that is not in the ledger yet and does nothing the rest of
# the time; a vintage already loaded is never re-fetched.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
zcta_backfill
log "done: $(table_rows zcta) areas across $(ch_query "SELECT count() FROM \`$DB\`.zcta_files FINAL") vintage(s)"
