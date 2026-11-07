#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 8 * * *
# timeout: 6h
# A bill's record changes whenever anything happens to it, and Congress sits most weekdays,
# so this rebuilds the whole thing daily. 600 MB is cheaper than working out which of 100,000
# bills moved.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables
govinfo_rebuild
log "done: $(table_rows govinfo_bills) bills"
