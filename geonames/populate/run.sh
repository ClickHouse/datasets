#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# The whole gazetteer: 600 MB of zips, 2.5 GB unpacked, 13.5 million places and 19.2 million
# alternate names. Idempotent - every table is replaced whole, so running it twice leaves
# exactly what running it once did.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget unzip
create_tables
dir="$WORK_DIR/dump"
geonames_fetch "$dir"
geonames_load "$dir"
rm -rf "$dir"
log "done: $(table_rows geonames) places, $(table_rows geonames_alternate_names) alternate names"
