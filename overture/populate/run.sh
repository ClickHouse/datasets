#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 48h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse aws
create_tables
rel="${OVERTURE_RELEASE:-$(overture_latest_release)}"
log "loading release $rel"
overture_rebuild "$rel"; state_set release "$rel"
