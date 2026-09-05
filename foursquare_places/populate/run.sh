#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables
dt="${FSQ_RELEASE:-$(fsq_latest_release)}"
log "loading release $dt"
fsq_rebuild "$dt"; state_set release "$dt"
