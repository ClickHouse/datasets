#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# The whole snapshot: 42 MB of JSON from GitHub, two small tables replaced. Idempotent.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl wget python3
create_tables
somafm_run
