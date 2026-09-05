#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 * * 1
# timeout: 6h
# NYC Open Data refreshes the current-year dataset regularly; rebuild the table weekly.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws wget
create_tables
nypd_load
log "done: latest report $(ch_query "SELECT max(date_reported) FROM \`$DB\`.nypd_complaints")"
