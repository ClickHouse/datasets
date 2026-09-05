#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 6 3 * *
# timeout: 48h
# GBIF publishes a new monthly snapshot on the 1st; rebuild when it appears.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables
snap="$(gbif_latest_snapshot)"
[ "$snap" != "$(state_get snapshot)" ] || { log "snapshot $snap already loaded"; exit 0; }
gbif_rebuild "$snap"; state_set snapshot "$snap"
