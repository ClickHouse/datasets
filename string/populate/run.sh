#!/usr/bin/env bash
# runner: inline
# mode: once
# timeout: 72h
# STRING v12.0, ~250 GB of gzip streamed; most of it is the links file (~13 h at the server's
# ~4.5 MB/s). Resumable: rerun after an interruption and each file continues where it stopped.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"
ensure_prereqs clickhouse curl pigz
create_tables

st_run
