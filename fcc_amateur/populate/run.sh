#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# The current weekly file, which is all the FCC serves: 197 MB of zip, 1.7 million licences and
# 5.2 million history rows. There is no backfill to do - past weeks are not published - so this is
# the same work the updater does, and running it twice on the same snapshot is a no-op.
#
#   FCC_FORCE=1   reload a snapshot already in the ledger
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip python3
create_tables
fcc_load
log "done: $(table_rows fcc_amateur_licenses) licences, $(table_rows fcc_amateur_history) history rows"
