#!/usr/bin/env bash
# runner: machine
# cpu: 16
# memory: 64G
# disk: 100G
# mode: once
# timeout: 96h
# Loads the geotagged Flickr photos. Needs HF_TOKEN: the source repository is gated (see lib.sh).
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl jq
create_tables
photos_load
log "done: $(table_rows photos) photos"
