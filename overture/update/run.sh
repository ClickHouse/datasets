#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 9 * * 4
# timeout: 48h
# Overture publishes monthly releases; rebuild when a new one appears.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables
rel="$(overture_latest_release)"
[ "$rel" != "$(state_get release)" ] || { log "release $rel already loaded"; exit 0; }
overture_rebuild "$rel"; state_set release "$rel"
