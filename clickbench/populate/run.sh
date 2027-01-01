#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse git python3
create_tables
clickbench_run
