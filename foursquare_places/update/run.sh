#!/usr/bin/env bash
# runner: inline
# mode: cron
# schedule: 0 10 * * 5
# timeout: 12h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables
dt="$(fsq_latest_release)"
[ "$dt" != "$(state_get release)" ] || { log "release $dt already loaded"; exit 0; }
fsq_rebuild "$dt"; state_set release "$dt"
