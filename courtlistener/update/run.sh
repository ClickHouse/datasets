#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 5 12 1,4,7,10 *
# timeout: 12h
# CourtListener cuts a snapshot at the end of each quarter and restates everything in it -
# an opinion scanned last week can be a 1911 case - so the update is the populate, and every
# table is replaced. The twelfth gives them a comfortable margin to finish writing it.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3 gcc lbzip2
create_tables
FETCH_FORCE=1 courtlistener_load
log "done: $(table_rows courtlistener_opinions) opinions"
