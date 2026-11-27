#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

pdb_run
