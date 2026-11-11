#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 1h
# Eighteen files, 1.3 MB, under a minute - and identical to the update, because the source is
# reloaded whole every time.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl
gml_run
