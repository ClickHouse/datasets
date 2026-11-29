#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# Loads all five collections of the current Materials Project build (about 1.25 GB of parquet,
# read straight from the public bucket). Safe to re-run: unchanged collections are skipped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl python3
create_tables

mp_run
