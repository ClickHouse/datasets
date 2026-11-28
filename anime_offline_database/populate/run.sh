#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# The newest release: 6 MB down, one table replaced.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd
create_tables
aod_run
