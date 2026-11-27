#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip
create_tables

bg_run
