#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 2h
# Eighteen zips, 81 MB, 15 million observations. Five minutes, and identical to the update
# script: there is nothing incremental about this source, so there is nothing for a backfill to
# do that the daily run does not.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl unzip python3
frb_run
