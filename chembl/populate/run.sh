#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# disk: 40G
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl aria2c
create_tables

cb_run
