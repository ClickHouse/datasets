#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 12h
# disk: 300G
# The first load. The same code path as the weekly update; this only creates the tables first.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl zstd
create_tables

nv_run
