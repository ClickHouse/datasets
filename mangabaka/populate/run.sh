#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# The current dump: 590 MB down, about three minutes of conversion, two tables replaced.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3 zstd
create_tables
mangabaka_run
