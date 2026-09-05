#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables
snap="${GBIF_SNAPSHOT:-$(gbif_latest_snapshot)}"
log "loading snapshot $snap"
gbif_rebuild "$snap"; state_set snapshot "$snap"
