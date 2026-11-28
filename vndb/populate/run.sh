#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 6h
# The current export, every table: 200 MB down, a minute of conversion, then 52 swaps.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd
create_tables
vndb_run
