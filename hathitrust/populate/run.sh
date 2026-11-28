#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# disk: 5G
# The newest monthly full Hathifile, 1.2 GB. The same code path as the update.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

ht_run

log "done: $(table_rows hathitrust_volumes) volumes"
