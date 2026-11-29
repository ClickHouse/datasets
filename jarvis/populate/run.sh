#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 3h
# Loads all eight JARVIS datasets into their seven tables (about 400 MB of zips from figshare).
# Safe to re-run: a table whose files have not changed on figshare is skipped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
create_tables

jarvis_run
