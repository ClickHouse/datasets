#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

rc_notes
rc_load_xrefs
rc_load_sequences
