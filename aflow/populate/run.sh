#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 24h
# Fetches every AFLOW entry from AFLUX - 4,096 sequential requests, ~45 GB of JSON, about five
# hours at the pace set in lib.sh - into a staging table and swaps it in. Resumable: a re-run
# continues the build in progress.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
create_tables

aflow_run
