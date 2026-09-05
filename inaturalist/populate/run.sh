#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$LIB_DIR/geo.sh"; source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables
inat_rebuild; state_set version "$(inat_source_version)"
